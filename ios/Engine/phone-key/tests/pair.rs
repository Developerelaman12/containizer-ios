//! Plays the iPhone: the other side of the same library asks for a pair, the way the settings of iOS 27 do.

use std::ffi::{CStr, CString, c_char, c_void};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::thread;
use std::time::Duration;

use idevice::remote_pairing::{RemotePairingClient, RpPairingFile, RpPairingSocket, RpPairingSocketProvider};
use phone_key::*;

struct App {
    codes: Sender<String>,
    key: Vec<u8>,
    trouble: String,
}

extern "C" fn code(digits: *const c_char, app: *mut c_void) {
    let app = unsafe { &mut *(app as *mut App) };
    app.codes.send(unsafe { CStr::from_ptr(digits) }.to_str().unwrap().into()).unwrap();
}

extern "C" fn made(bytes: *const u8, length: usize, app: *mut c_void) {
    unsafe { &mut *(app as *mut App) }.key = unsafe { std::slice::from_raw_parts(bytes, length) }.to_vec();
}

extern "C" fn failed(why: *const c_char, app: *mut c_void) {
    unsafe { &mut *(app as *mut App) }.trouble = unsafe { CStr::from_ptr(why) }.to_str().unwrap().into();
}

/// The app waits, and `phone` does its part with the port and the codes.
fn meet(phone: impl FnOnce(u16, Receiver<String>, &dyn Fn())) -> (i32, App) {
    let key = unsafe { phone_key_open(CString::new("Containizer").unwrap().as_ptr()) };
    assert!(!key.is_null());
    let port = unsafe { phone_key_port(key) };
    let (codes, seen) = channel();
    let shared = key as usize;
    let waiting = thread::spawn(move || {
        let mut app = App { codes, key: vec![], trouble: String::new() };
        let end = unsafe { phone_key_wait(shared as *const PhoneKey, &mut app as *mut App as *mut c_void, code, made, failed) };
        (end, app)
    });
    phone(port, seen, &|| unsafe { phone_key_stop(shared as *const PhoneKey) });
    let result = waiting.join().unwrap();
    unsafe { phone_key_close(key) };
    result
}

fn ask(port: u16, codes: &Receiver<String>, typed: impl Fn(String) -> String) {
    let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    runtime.block_on(async {
        let stream = tokio::net::TcpStream::connect(("127.0.0.1", port)).await.unwrap();
        let mut file = RpPairingFile::generate("iPhone");
        let mut socket = RpPairingSocket::new(stream);
        let hello = r#"{"request": {"_0": {"handshake": {"_0": {"hostOptions": {"attemptPairVerify": false}, "wireProtocolVersion": 26}}}}}"#;
        socket.send_plain(serde_json::from_str::<serde_json::Value>(hello).unwrap(), 0).await.unwrap();
        socket.recv_plain().await.unwrap();
        let mut phone = RemotePairingClient::new(socket, "iPhone");
        let code = async || typed(codes.recv_timeout(Duration::from_secs(5)).unwrap());
        let _ = phone.pair(&mut file, code).await;
    });
}

#[test]
fn the_iphone_gets_told_where_to_ask() {
    let key = unsafe { phone_key_open(CString::new("Containizer").unwrap().as_ptr()) };
    let mut length = 0;
    let record = unsafe { std::slice::from_raw_parts(phone_key_record(key, &mut length), length as usize) }.to_vec();
    let service = unsafe { CStr::from_ptr(phone_key_service(key)) }.to_str().unwrap().to_owned();
    unsafe { phone_key_close(key) };

    let mut lines = vec![];
    let mut rest = &record[..];
    while let Some((&length, tail)) = rest.split_first() {
        let (line, tail) = tail.split_at(length as usize);
        lines.push(std::str::from_utf8(line).unwrap());
        rest = tail;
    }
    assert!(lines.contains(&"name=Containizer"));
    assert!(lines.contains(&format!("identifier={service}").as_str()));
    // The same after every opening: the iPhone keeps only one pair for the app.
    let again = PhoneKey::open("Containizer").unwrap();
    assert_eq!(unsafe { CStr::from_ptr(phone_key_service(&again)) }.to_str().unwrap(), service);
}

#[test]
fn a_stop_ends_the_waiting() {
    let (end, app) = meet(|_, _, stop| stop());
    assert_eq!(end, 2);
    assert!(app.key.is_empty());
}

#[test]
fn strangers_do_not_disturb() {
    let (end, _) = meet(|port, _, stop| {
        use std::io::Write;
        let silent = std::net::TcpStream::connect(("127.0.0.1", port)).unwrap();
        for text in [&b"GET / HTTP/1.1\r\n\r\n"[..], b"RPPairing\0\x02{}", b"RPPairing\xff\xff"] {
            std::net::TcpStream::connect(("127.0.0.1", port)).unwrap().write_all(text).unwrap();
        }
        thread::sleep(Duration::from_millis(300));
        stop();
        drop(silent);
    });
    assert_eq!(end, 2);
}

/// Only a real iPhone can go to the end: the library that plays it here does not tell the number of the phone.
/// But the number is asked for only after the code and everything secret have fitted.
#[test]
fn the_right_code_opens_the_way() {
    let (end, app) = meet(|port, codes, _| {
        ask(port, &codes, |code| code);
    });
    assert_eq!(end, 1);
    assert!(app.trouble.contains("remotepairing_udid"), "{}", app.trouble);
}

#[test]
fn a_wrong_code_makes_none() {
    let (end, app) = meet(|port, codes, _| {
        ask(port, &codes, |code| if code == "000000" { "111111".into() } else { "000000".into() });
    });
    assert_eq!(end, 1);
    assert!(app.key.is_empty());
    assert!(!app.trouble.contains("remotepairing_udid"), "{}", app.trouble);
}
