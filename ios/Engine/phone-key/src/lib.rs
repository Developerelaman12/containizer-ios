// SPDX-License-Identifier: GPL-3.0-or-later

//! What the app does for itself in the place of a computer: it makes the key that lets an iPhone allow translated
//! code to itself, and it renews the permission of Apple to open at all (apple.rs, install.rs).
//!
//! An iPhone with iOS 27 can pair with a computer that it finds in the network. Here the app plays that computer for
//! its own iPhone: it waits at a port, Swift tells the iPhone about the port, and the player confirms the pair in the
//! settings with a code from the app. The rules of the talk itself come from the library idevice.
//! PhoneKey.h is what Swift sees of this.

use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::io;
use std::net::{IpAddr, Ipv4Addr, SocketAddr, TcpListener};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

use idevice::IdeviceError;
use idevice::remote_pairing::{PairableHost, PairableHostInfo, RpPairingFile, RpPairingSocket};
use tokio::sync::Notify;
use tokio::task::JoinSet;

mod apple;
mod install;
mod signature;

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

// MARK: The permission of Apple

/// Why it was not renewed. The numbers are those of PhoneKey.h, and the words are for the log.
#[derive(Debug)]
pub enum Trouble {
    Other(String),
    /// The player did not want to go on.
    Stopped,
    NoAnswer(String),
    /// Apple says no, with its own number and words.
    Refused(i64, String),
    /// It has not signed this app.
    OtherAppleId,
    /// What was kept of the sign-in is not good any more.
    SignInAgain,
    /// Another permission would not help this copy of the app.
    InstallAgain(String),
    BadKey(String),
}

impl Trouble {
    fn parts(self) -> (c_int, i64, String) {
        match self {
            Trouble::Other(words) => (1, 0, words),
            Trouble::Stopped => (2, 0, String::new()),
            Trouble::NoAnswer(words) => (3, 0, words),
            Trouble::Refused(code, words) => (4, code, words),
            Trouble::OtherAppleId => (5, 0, String::new()),
            Trouble::SignInAgain => (6, 0, String::new()),
            Trouble::InstallAgain(words) => (7, 0, words),
            Trouble::BadKey(words) => (8, 0, words),
        }
    }
}

type Done = extern "C" fn(*const u8, usize, *mut c_void);
type Failed = extern "C" fn(c_int, i64, *const c_char, *mut c_void);

/// Works until the end on this thread. A mistake in a library must not close the app.
fn run(work: impl Future<Output = Result<Vec<u8>, Trouble>>, context: *mut c_void, done: Done, failed: Failed) {
    let end = catch_unwind(AssertUnwindSafe(|| {
        let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build();
        runtime.map_err(|error| Trouble::Other(error.to_string()))?.block_on(work)
    }));
    match end.unwrap_or(Err(Trouble::Other("a mistake inside".into()))) {
        Ok(bytes) => done(bytes.as_ptr(), bytes.len(), context),
        Err(trouble) => {
            let (kind, code, words) = trouble.parts();
            failed(kind, code, CString::new(words.replace('\0', " ")).unwrap_or_default().as_ptr(), context);
        }
    }
}

struct Asker {
    ask: extern "C" fn(*const c_char, *mut c_char, usize, *mut c_void),
    context: *mut c_void,
}
// It goes back only to who has given it, on the same thread.
unsafe impl Send for Asker {}
unsafe impl Sync for Asker {}

impl Asker {
    fn ask(&self, question: apple::Question) -> apple::Answer {
        let question = CString::new(serde_json::to_string(&question).unwrap_or_default()).unwrap_or_default();
        let mut answer = [0u8; 256];
        (self.ask)(question.as_ptr(), answer.as_mut_ptr().cast(), answer.len(), self.context);
        CStr::from_bytes_until_nul(&answer).ok().and_then(|text| serde_json::from_slice(text.to_bytes()).ok()).unwrap_or_default()
    }
}

/// # Safety
/// The texts end with zero.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn apple_sign_in(
    apple_id: *const c_char,
    password: *const c_char,
    team: *const c_char,
    context: *mut c_void,
    ask: extern "C" fn(*const c_char, *mut c_char, usize, *mut c_void),
    done: Done,
    failed: Failed,
) {
    let text = |text: *const c_char| unsafe { CStr::from_ptr(text) }.to_string_lossy().into_owned();
    let (apple_id, password, team) = (text(apple_id), text(password), text(team));
    let asker = Asker { ask, context };
    let work = async {
        let account = apple::sign_in(apple_id.trim(), &password, &team, |question| asker.ask(question)).await?;
        serde_json::to_vec(&account).map_err(|error| Trouble::Other(error.to_string()))
    };
    run(work, context, done, failed);
}

/// # Safety
/// The bytes can be read, and `name` ends with zero.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn apple_new_profile(
    account: *const u8,
    account_length: usize,
    old: *const u8,
    old_length: usize,
    name: *const c_char,
    context: *mut c_void,
    done: Done,
    failed: Failed,
) {
    let (account, old) = unsafe { (std::slice::from_raw_parts(account, account_length), std::slice::from_raw_parts(old, old_length)) };
    let name = unsafe { CStr::from_ptr(name) }.to_string_lossy();
    let work = async {
        // An account of an older kind cannot be read.
        let account = serde_json::from_slice(account).map_err(|_| Trouble::SignInAgain)?;
        apple::new_profile(&account, old, &name).await
    };
    run(work, context, done, failed);
}

/// # Safety
/// The bytes can be read, and `address` ends with zero.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phone_install_profile(
    key: *const u8,
    key_length: usize,
    address: *const c_char,
    port: u16,
    profile: *const u8,
    profile_length: usize,
    context: *mut c_void,
    done: Done,
    failed: Failed,
) {
    let (key, profile) = unsafe { (std::slice::from_raw_parts(key, key_length), std::slice::from_raw_parts(profile, profile_length)) };
    let address = unsafe { CStr::from_ptr(address) }.to_string_lossy().parse::<IpAddr>();
    let work = async {
        let address = address.map_err(|error| Trouble::Other(error.to_string()))?;
        install::install(key, SocketAddr::new(address, port), profile.to_vec()).await.map(|()| vec![])
    };
    run(work, context, done, failed);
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
