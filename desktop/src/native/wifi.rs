//! Sinal e velocidade do Wi-Fi. No Windows 11, a leitura depende da permissão de Localização.

use deskweb_core::platform::Wifi;
use windows::Win32::Foundation::HANDLE;
use windows::Win32::NetworkManagement::WiFi::{
    WLAN_CONNECTION_ATTRIBUTES, WLAN_INTERFACE_INFO_LIST, WlanCloseHandle, WlanEnumInterfaces, WlanFreeMemory, WlanOpenHandle,
    WlanQueryInterface, wlan_interface_state_connected, wlan_intf_opcode_current_connection,
};

pub fn signal() -> Option<Wifi> {
    const WINDOWS_VISTA_OR_NEWER: u32 = 2;
    let (mut client, mut version) = (HANDLE::default(), 0);
    unsafe {
        if WlanOpenHandle(WINDOWS_VISTA_OR_NEWER, None, &mut version, &mut client) != 0 {
            return None; // computador sem Wi-Fi
        }
        let wifi = read(client);
        WlanCloseHandle(client, None);
        wifi
    }
}

unsafe fn read(client: HANDLE) -> Option<Wifi> {
    let mut list: *mut WLAN_INTERFACE_INFO_LIST = std::ptr::null_mut();
    unsafe {
        if WlanEnumInterfaces(client, None, &mut list) != 0 {
            return None;
        }
        let count = (*list).dwNumberOfItems as usize;
        let first = (&raw const (*list).InterfaceInfo).cast::<windows::Win32::NetworkManagement::WiFi::WLAN_INTERFACE_INFO>();
        let connected = std::slice::from_raw_parts(first, count).iter().find(|i| i.isState == wlan_interface_state_connected);
        let interface = connected.map(|i| i.InterfaceGuid);
        WlanFreeMemory(list.cast());

        let (mut size, mut data) = (0, std::ptr::null_mut());
        let operation = wlan_intf_opcode_current_connection;
        if WlanQueryInterface(client, &interface?, operation, None, &mut size, &mut data, None) != 0 {
            return None;
        }
        let link = (*data.cast::<WLAN_CONNECTION_ATTRIBUTES>()).wlanAssociationAttributes;
        WlanFreeMemory(data);
        // A documentação define a qualidade como uma reta: 0% é -100 dBm e 100% é -50 dBm. A velocidade vem em kbps.
        Some(Wifi { rssi: link.wlanSignalQuality as i32 / 2 - 100, tx_rate: f64::from(link.ulTxRate) / 1000.0 })
    }
}
