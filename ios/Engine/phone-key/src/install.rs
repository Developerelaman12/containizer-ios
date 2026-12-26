// SPDX-License-Identifier: GPL-3.0-or-later

//! Hands a new permission over to the iPhone. The app connects to its own iPhone the way a computer does, with the key.

use std::net::SocketAddr;
use std::time::Duration;

use idevice::RsdService;
use idevice::misagent::MisagentClient;
use idevice::remote_pairing::{RemotePairingClient, RpPairingFile, RpPairingSocket, connect_tls_psk_tunnel_native};
use idevice::rsd::RsdHandshake;
use idevice::tcp::adapter::Adapter;
use tokio::net::TcpStream;

use crate::Trouble;

const PATIENCE: Duration = Duration::from_secs(20);

pub async fn install(key: &[u8], iphone: SocketAddr, profile: Vec<u8>) -> Result<(), Trouble> {
    let key = RpPairingFile::from_bytes(key).map_err(|error| Trouble::BadKey(error.to_string()))?;
    tokio::time::timeout(PATIENCE, talk(key, iphone, profile)).await.unwrap_or(Err(Trouble::NoAnswer("no answer in time".into())))
}

async fn talk(mut key: RpPairingFile, iphone: SocketAddr, profile: Vec<u8>) -> Result<(), Trouble> {
    let door = TcpStream::connect(iphone).await.map_err(|error| Trouble::NoAnswer(error.to_string()))?;
    let mut client = RemotePairingClient::new(RpPairingSocket::new(door), "Containizer");
    // Only a look whether the key is good. A usual connection would ask for a new pair, with a code that nobody sees.
    client.attempt_pair_verify().await.map_err(|error| Trouble::BadKey(error.to_string()))?;
    client.validate_pairing(&mut key).await.map_err(|error| Trouble::BadKey(error.to_string()))?;

    let port = client.create_tcp_listener().await.map_err(other)?;
    let road = TcpStream::connect((iphone.ip(), port)).await.map_err(other)?;
    let tunnel = connect_tls_psk_tunnel_native(road, client.encryption_key()).await.map_err(other)?;
    let (me, it) = (tunnel.info.client_address.parse().map_err(other)?, tunnel.info.server_address.parse().map_err(other)?);
    let (size, services) = (tunnel.info.mtu as usize, tunnel.info.server_rsd_port);
    let mut network = Adapter::new(Box::new(tunnel.into_inner()), me, it);
    // Without the headers of IPv6 and TCP.
    network.set_mss(size.saturating_sub(60));
    let mut network = network.to_async_handle();

    let list = network.connect(services).await.map_err(other)?;
    let mut list = RsdHandshake::new(list).await.map_err(other)?;
    let mut keeper = MisagentClient::connect_rsd(&mut network, &mut list).await.map_err(other)?;
    keeper.install(profile).await.map_err(other)
}

fn other(error: impl std::fmt::Display) -> Trouble {
    Trouble::Other(error.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn an_iphone_that_is_not_there_or_not_an_iphone() {
        let key = RpPairingFile::generate("Containizer").to_bytes();
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let place = listener.local_addr().unwrap();
        // Closes every visit at once.
        let closing = tokio::spawn(async move { while let Ok((visit, _)) = listener.accept().await { drop(visit) } });
        assert!(matches!(install(&key, place, vec![]).await, Err(Trouble::BadKey(_))));
        closing.abort();
        let _ = closing.await;
        assert!(matches!(install(&key, place, vec![]).await, Err(Trouble::NoAnswer(_))));
        assert!(matches!(install(b"no key", place, vec![]).await, Err(Trouble::BadKey(_))));
    }
}
