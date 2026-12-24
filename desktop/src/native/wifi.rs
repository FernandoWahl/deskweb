//! Nome, sinal e velocidade do Wi-Fi. No Windows 11, a leitura depende da permissão de Localização.

use deskweb_core::platform::{Denied, Wifi};
use windows::Win32::Foundation::{ERROR_ACCESS_DENIED, HANDLE};
use windows::Win32::NetworkManagement::WiFi::{
    WLAN_ASSOCIATION_ATTRIBUTES, WLAN_CONNECTION_ATTRIBUTES, WLAN_INTERFACE_INFO_LIST, WlanCloseHandle, WlanEnumInterfaces, WlanFreeMemory,
    WlanOpenHandle, WlanQueryInterface, wlan_interface_state_connected, wlan_intf_opcode_current_connection,
};

pub fn signal() -> Option<Wifi> {
    let link = link().ok()??;
    // A documentação define a qualidade como uma reta: 0% é -100 dBm e 100% é -50 dBm. A velocidade vem em kbps.
    Some(Wifi { rssi: link.wlanSignalQuality as i32 / 2 - 100, tx_rate: f64::from(link.ulTxRate) / 1000.0 })
}

pub fn name() -> Result<Option<String>, Denied> {
    Ok(link()?.map(|link| {
        let name = &link.dot11Ssid.ucSSID;
        String::from_utf8_lossy(&name[..name.len().min(link.dot11Ssid.uSSIDLength as usize)]).into_owned()
    }))
}

fn link() -> Result<Option<WLAN_ASSOCIATION_ATTRIBUTES>, Denied> {
    const WINDOWS_VISTA_OR_NEWER: u32 = 2;
    let (mut client, mut version) = (HANDLE::default(), 0);
    unsafe {
        if WlanOpenHandle(WINDOWS_VISTA_OR_NEWER, None, &mut version, &mut client) != 0 {
            return Ok(None); // computador sem Wi-Fi
        }
        let link = read(client);
        WlanCloseHandle(client, None);
        link
    }
}

unsafe fn read(client: HANDLE) -> Result<Option<WLAN_ASSOCIATION_ATTRIBUTES>, Denied> {
    let mut list: *mut WLAN_INTERFACE_INFO_LIST = std::ptr::null_mut();
    unsafe {
        if WlanEnumInterfaces(client, None, &mut list) != 0 {
            return Ok(None);
        }
        let count = (*list).dwNumberOfItems as usize;
        let first = (&raw const (*list).InterfaceInfo).cast::<windows::Win32::NetworkManagement::WiFi::WLAN_INTERFACE_INFO>();
        let connected = std::slice::from_raw_parts(first, count).iter().find(|i| i.isState == wlan_interface_state_connected);
        let interface = connected.map(|i| i.InterfaceGuid);
        WlanFreeMemory(list.cast());
        let Some(interface) = interface else { return Ok(None) };

        let (mut size, mut data) = (0, std::ptr::null_mut());
        let operation = wlan_intf_opcode_current_connection;
        match WlanQueryInterface(client, &interface, operation, None, &mut size, &mut data, None) {
            0 => {
                let link = (*data.cast::<WLAN_CONNECTION_ATTRIBUTES>()).wlanAssociationAttributes;
                WlanFreeMemory(data);
                Ok(Some(link))
            }
            error if error == ERROR_ACCESS_DENIED.0 => Err(Denied),
            _ => Ok(None),
        }
    }
}
