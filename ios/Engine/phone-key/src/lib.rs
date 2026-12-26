// SPDX-License-Identifier: GPL-3.0-or-later

//! Makes the key that lets an iPhone allow translated code to itself, without a computer.
//!
//! An iPhone with iOS 27 can pair with a computer that it finds in the network. Here the app plays that computer for
//! its own iPhone: it waits at a port, Swift tells the iPhone about the port, and the player confirms the pair in the
//! settings with a code from the app. The rules of the talk itself come from the library idevice.
//! PhoneKey.h is what Swift sees of this.

use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::io;
use std::net::{Ipv4Addr, TcpListener};
use std::ptr;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

use idevice::IdeviceError;
use idevice::remote_pairing::{PairableHost, PairableHostInfo, RpPairingFile, RpPairingSocket};
use tokio::sync::Notify;
use tokio::task::JoinSet;

/// iOS shows a computer with this picture.
const MODEL: &str = "Mac17,7";

pub struct PhoneKey {
    port: u16,
    service: CString,
    record: Vec<u8>,
    parts: Mutex<Option<Parts>>,
    stop: Notify,
}

struct Parts {
    listener: TcpListener,
    /// Everything of the key but the answer of the iPhone.
    draft: RpPairingFile,
    host: PairableHostInfo,
}

enum End {
    Stopped,
    Trouble(String),
}

impl PhoneKey {
    pub fn open(name: &str) -> io::Result<PhoneKey> {
        let listener = TcpListener::bind((Ipv4Addr::UNSPECIFIED, 0))?;
        listener.set_nonblocking(true)?;
        let port = listener.local_addr()?.port();
        // The name of a pair comes from the name of the app, so a new key takes the place of the old one in the iPhone.
        let draft = RpPairingFile::generate(name);
        let host = PairableHostInfo::generate(name, MODEL);
        let mut record = Vec::new();
        for (key, value) in host.mdns_txt_records(&draft.identifier) {
            let line = format!("{key}={value}");
            record.push(u8::try_from(line.len()).map_err(|_| io::ErrorKind::InvalidInput)?);
            record.extend(line.bytes());
        }
        let service = CString::new(draft.identifier.clone())?;
        Ok(PhoneKey { port, service, record, parts: Mutex::new(Some(Parts { listener, draft, host })), stop: Notify::new() })
    }

    /// Lasts until the key is there. `show` gets the code that the player must type in the settings.
    fn wait(&self, show: impl Fn(&str) + Copy) -> Result<Vec<u8>, End> {
        let parts = self.parts.lock().ok().and_then(|mut parts| parts.take()).ok_or(End::Trouble("used already".into()))?;
        let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build().map_err(trouble)?;
        runtime.block_on(async {
            tokio::select! {
                biased;
                () = self.stop.notified() => Err(End::Stopped),
                key = pair(parts, show) => key,
            }
        })
    }
}

fn trouble(error: impl std::fmt::Display) -> End {
    End::Trouble(error.to_string())
}

async fn pair(parts: Parts, show: impl Fn(&str) + Copy) -> Result<Vec<u8>, End> {
    let listener = tokio::net::TcpListener::from_std(parts.listener).map_err(trouble)?;
    let shown = AtomicBool::new(false);
    // Others in the network may look what is at this port. They must not keep the iPhone waiting.
    let mut talks = JoinSet::new();
    let (tell, mut told) = tokio::sync::mpsc::unbounded_channel::<String>();
    loop {
        tokio::select! {
            guest = listener.accept() => {
                let (stream, _) = guest.map_err(trouble)?;
                talks.spawn(talk(stream, parts.draft.clone(), parts.host.clone(), tell.clone()));
            }
            Some(code) = told.recv() => {
                shown.store(true, Ordering::Relaxed);
                show(&code);
            }
            Some(end) = talks.join_next() => match end {
                Ok(Ok(key)) => return Ok(key),
                // Without a code it was not the iPhone.
                _ if !shown.load(Ordering::Relaxed) => {}
                Ok(Err(error)) => return Err(trouble(error)),
                Err(error) => return Err(trouble(error)),
            },
        }
    }
}

async fn talk(
    stream: tokio::net::TcpStream, mut key: RpPairingFile, host: PairableHostInfo, tell: tokio::sync::mpsc::UnboundedSender<String>,
) -> Result<Vec<u8>, IdeviceError> {
    PairableHost::new(RpPairingSocket::new_device(stream), host)
        .accept(&mut key, |code| {
            let _ = tell.send(code);
            async {}
        })
        .await?;
    Ok(key.to_bytes())
}

// MARK: For Swift, see PhoneKey.h

/// # Safety
/// `name` is a text that ends with zero.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_open(name: *const c_char) -> *mut PhoneKey {
    let name = unsafe { CStr::from_ptr(name) }.to_string_lossy();
    PhoneKey::open(&name).map_or(ptr::null_mut(), |key| Box::into_raw(Box::new(key)))
}

/// # Safety
/// `key` comes from `phone_key_open` and is not closed yet. The same goes for the functions below.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_port(key: *const PhoneKey) -> u16 {
    unsafe { &*key }.port
}

/// # Safety
/// See `phone_key_port`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_service(key: *const PhoneKey) -> *const c_char {
    unsafe { &*key }.service.as_ptr()
}

/// # Safety
/// See `phone_key_port`. `length` can be written to.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_record(key: *const PhoneKey, length: *mut u16) -> *const u8 {
    let record = &unsafe { &*key }.record;
    unsafe { *length = record.len() as u16 };
    record.as_ptr()
}

/// # Safety
/// See `phone_key_port`. The functions only read what they are given.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_wait(
    key: *const PhoneKey,
    context: *mut c_void,
    code: extern "C" fn(*const c_char, *mut c_void),
    made: extern "C" fn(*const u8, usize, *mut c_void),
    failed: extern "C" fn(*const c_char, *mut c_void),
) -> c_int {
    let text = |text: &str| CString::new(text.replace('\0', " ")).unwrap_or_default();
    match unsafe { &*key }.wait(|digits| code(text(digits).as_ptr(), context)) {
        Ok(bytes) => {
            made(bytes.as_ptr(), bytes.len(), context);
            0
        }
        Err(End::Trouble(why)) => {
            failed(text(&why).as_ptr(), context);
            1
        }
        Err(End::Stopped) => 2,
    }
}

/// # Safety
/// See `phone_key_port`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_stop(key: *const PhoneKey) {
    unsafe { &*key }.stop.notify_one();
}

/// # Safety
/// See `phone_key_port`. Nobody waits for it any more.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_key_close(key: *mut PhoneKey) {
    drop(unsafe { Box::from_raw(key) });
}

#[cfg(test)]
mod tests {
    /// The same that PairingKey.swift looks at.
    #[test]
    fn a_key_has_all_its_parts() {
        let key: plist::Dictionary = plist::from_bytes(&super::RpPairingFile::generate("Containizer").to_bytes()).unwrap();
        assert_eq!(key["public_key"].as_data().unwrap().len(), 32);
        assert_eq!(key["private_key"].as_data().unwrap().len(), 32);
        assert!(!key["identifier"].as_string().unwrap().is_empty());
    }
}
