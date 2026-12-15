# How the modules use each other

Which library, device, resource and handler opens which, in three charts:
the ROM, the modules on the disk, and the classes. An arrow goes from a
module to one its code names - by a constant that holds the name, or the
name itself - to open and call it. A dashed arrow is a module opened by
a name that arrives at run time - from a mount entry, a caller, an
interface's file or a file's type - drawn to the ones it is on this
machine, or one a module is handed and does not open: rtg.library, by
the display drivers on its list.

The charts are made from the source: `./zig build modchart` writes them,
and `./zig build test` fails when one is out of date.

Three are left out because nearly everything uses them:

- **exec.library**, which every module is built on;
- **utility.library**, for tag lists, hooks and dates;
- **expansion.library**, which every driver asks for its part of the
  board.

A module no arrow touches is in no chart: platform.resource and
watchdog.resource, for one, which only programs open.

Colours: libraries blue, devices green, resources amber, handlers pink,
classes violet. Grey is a ROM module in a chart about the disk.

## The ROM

<!-- modchart rom -->
```mermaid
flowchart TB
    m_Shell["Shell"]
    m_acpi_resource["acpi.resource"]
    m_amdgpu_resource["amdgpu.resource"]
    m_audio_device["audio.device"]
    m_battclock_resource["battclock.resource"]
    m_battery_resource["battery.resource"]
    m_con_handler["con-handler"]
    m_console_device["console.device"]
    m_display_drivers["display drivers"]
    m_dma_resource["dma.resource"]
    m_dos_library["dos.library"]
    m_expander_resource["expander.resource"]
    m_flash_device["flash.device"]
    m_flashfs_handler["flashfs-handler"]
    m_gpio_resource["gpio.resource"]
    m_graphics_library["graphics.library"]
    m_i2c_device["i2c.device"]
    m_input_device["input.device"]
    m_intuition_library["intuition.library"]
    m_jpeg_resource["jpeg.resource"]
    m_keyboard_device["keyboard.device"]
    m_keymap_library["keymap.library"]
    m_layers_library["layers.library"]
    m_motion_library["motion.library"]
    m_mouse_device["mouse.device"]
    m_nil_handler["nil-handler"]
    m_pipe_handler["pipe-handler"]
    m_platform_resource["platform.resource"]
    m_power_resource["power.resource"]
    m_ps2_resource["ps2.resource"]
    m_ram_handler["ram-handler"]
    m_ramlib_library["ramlib.library"]
    m_rta_library["rta.library"]
    m_rtg_library["rtg.library"]
    m_serial_device["serial.device"]
    m_sound_drivers["sound drivers"]
    m_thermal_resource["thermal.resource"]
    m_timer_device["timer.device"]
    m_touch_device["touch.device"]
    m_unicode_library["unicode.library"]
    m_usbport_resource["usbport.resource"]
    m_usbserial_device["usbserial.device"]
    m_vchiq_resource["vchiq.resource"]
    m_video_resource["video.resource"]
    m_watchdog_resource["watchdog.resource"]

    m_Shell --> m_dos_library
    m_acpi_resource --> m_platform_resource
    m_amdgpu_resource --> m_platform_resource
    m_audio_device --> m_rta_library
    m_audio_device --> m_rtg_library
    m_audio_device --> m_timer_device
    m_battclock_resource --> m_i2c_device
    m_battclock_resource --> m_timer_device
    m_battery_resource --> m_expander_resource
    m_battery_resource --> m_gpio_resource
    m_battery_resource --> m_timer_device
    m_con_handler --> m_console_device
    m_con_handler --> m_dos_library
    m_con_handler --> m_intuition_library
    m_con_handler --> m_serial_device
    m_con_handler --> m_timer_device
    m_con_handler --> m_unicode_library
    m_con_handler --> m_usbserial_device
    m_console_device --> m_graphics_library
    m_console_device --> m_input_device
    m_console_device --> m_intuition_library
    m_console_device --> m_keymap_library
    m_console_device --> m_layers_library
    m_console_device --> m_unicode_library
    m_display_drivers --> m_amdgpu_resource
    m_display_drivers --> m_dma_resource
    m_display_drivers --> m_dos_library
    m_display_drivers --> m_expander_resource
    m_display_drivers --> m_gpio_resource
    m_display_drivers --> m_i2c_device
    m_display_drivers -.-> m_rtg_library
    m_dos_library --> m_intuition_library
    m_dos_library --> m_timer_device
    m_expander_resource --> m_i2c_device
    m_flashfs_handler --> m_dos_library
    m_flashfs_handler -.-> m_flash_device
    m_flashfs_handler -.-> m_timer_device
    m_flashfs_handler --> m_unicode_library
    m_graphics_library --> m_rtg_library
    m_graphics_library --> m_unicode_library
    m_i2c_device --> m_gpio_resource
    m_input_device --> m_keyboard_device
    m_input_device --> m_mouse_device
    m_input_device --> m_timer_device
    m_input_device --> m_touch_device
    m_intuition_library --> m_audio_device
    m_intuition_library --> m_graphics_library
    m_intuition_library --> m_input_device
    m_intuition_library --> m_keyboard_device
    m_intuition_library --> m_keymap_library
    m_intuition_library --> m_layers_library
    m_intuition_library --> m_motion_library
    m_intuition_library --> m_rtg_library
    m_intuition_library --> m_timer_device
    m_intuition_library --> m_unicode_library
    m_jpeg_resource --> m_amdgpu_resource
    m_jpeg_resource --> m_dma_resource
    m_jpeg_resource --> m_timer_device
    m_jpeg_resource --> m_vchiq_resource
    m_jpeg_resource --> m_watchdog_resource
    m_keyboard_device --> m_timer_device
    m_keymap_library --> m_dos_library
    m_keymap_library --> m_unicode_library
    m_layers_library --> m_graphics_library
    m_layers_library --> m_rtg_library
    m_motion_library --> m_timer_device
    m_mouse_device --> m_timer_device
    m_nil_handler --> m_dos_library
    m_pipe_handler --> m_dos_library
    m_power_resource --> m_acpi_resource
    m_power_resource --> m_battclock_resource
    m_power_resource --> m_dos_library
    m_ps2_resource --> m_keyboard_device
    m_ps2_resource --> m_mouse_device
    m_ram_handler --> m_dos_library
    m_ram_handler -.-> m_timer_device
    m_ramlib_library --> m_dos_library
    m_rtg_library --> m_dos_library
    m_rtg_library --> m_timer_device
    m_serial_device --> m_gpio_resource
    m_serial_device -.-> m_timer_device
    m_sound_drivers --> m_dma_resource
    m_sound_drivers --> m_dos_library
    m_sound_drivers --> m_gpio_resource
    m_sound_drivers --> m_i2c_device
    m_sound_drivers --> m_rta_library
    m_sound_drivers --> m_rtg_library
    m_sound_drivers --> m_timer_device
    m_thermal_resource --> m_acpi_resource
    m_thermal_resource --> m_power_resource
    m_thermal_resource --> m_timer_device
    m_touch_device --> m_expander_resource
    m_touch_device --> m_gpio_resource
    m_touch_device --> m_i2c_device
    m_touch_device --> m_rtg_library
    m_touch_device --> m_timer_device
    m_usbserial_device --> m_usbport_resource
    m_video_resource --> m_amdgpu_resource
    m_video_resource --> m_dos_library
    m_video_resource --> m_timer_device
    m_video_resource --> m_vchiq_resource

    classDef lib fill:#dbeafe,stroke:#2563eb,color:#111827
    class m_display_drivers,m_dos_library,m_graphics_library,m_intuition_library,m_keymap_library,m_layers_library,m_motion_library,m_ramlib_library,m_rta_library,m_rtg_library,m_sound_drivers,m_unicode_library lib
    classDef dev fill:#dcfce7,stroke:#16a34a,color:#111827
    class m_audio_device,m_console_device,m_flash_device,m_i2c_device,m_input_device,m_keyboard_device,m_mouse_device,m_serial_device,m_timer_device,m_touch_device,m_usbserial_device dev
    classDef res fill:#fef3c7,stroke:#d97706,color:#111827
    class m_acpi_resource,m_amdgpu_resource,m_battclock_resource,m_battery_resource,m_dma_resource,m_expander_resource,m_gpio_resource,m_jpeg_resource,m_platform_resource,m_power_resource,m_ps2_resource,m_thermal_resource,m_usbport_resource,m_vchiq_resource,m_video_resource,m_watchdog_resource res
    classDef hand fill:#fce7f3,stroke:#db2777,color:#111827
    class m_Shell,m_con_handler,m_flashfs_handler,m_nil_handler,m_pipe_handler,m_ram_handler hand
```
<!-- modchart end -->

- **The display drivers** are the board's: rgbboard on the 7B, dcsboard
  on the ES3C35P, qemuboard in QEMU, and the command bus a panel is
  spoken to over - qspibus. Each opens only what its panel needs.
- **The sound drivers** are the board's too: i2s, a line on the chip's
  I2S controller, and over it es8311 (the codec, set up over i2c.device)
  on the ES3C35P and the ESP32-P4-PC, or i2samp (amplifiers that take I2S)
  on the CrowPanel; null in both QEMUs. Each makes its outputs with
  rta.library, and audio.device plays through the first on its list.
- **ramlib.library** sits in front of `OpenLibrary` and `OpenDevice`: a library
  or device not in memory it loads from `LIBS:` or `DEVS:` through
  dos.library. A handler on the disk dos loads from `HANDLERS:` itself.
- **flash.device** reads the flash disk's RigidDiskBlock when it starts
  and hands a device node per partition to expansion.library, which keeps
  them until dos.library is up and takes them in.
- **dos.library** opens intuition.library when an error is asked about on
  the screen. It starts each handler the first time its device is used,
  and reaches it by packets: no arrow goes to a handler.
- **input.device** reads keyboard, mouse and touch.device - whichever the
  board has - and hands their events down its chain of handlers,
  intuition's among them.

## On the disk

<!-- modchart disk -->
```mermaid
flowchart TB
    m_aac_acodec["aac.acodec"]
    m_ac3_acodec["ac3.acodec"]
    m_acm_device["acm.device"]
    m_aic8800_device["aic8800.device"]
    m_anvil_library["anvil.library"]
    m_asl_library["asl.library"]
    m_audiocodec_library["audiocodec.library"]
    m_av1_vcodec["av1.vcodec"]
    m_battery_docklet["battery.docklet"]
    m_battery_resource["battery.resource"]
    m_bluetooth_device["bluetooth.device"]
    m_bluetooth_library["bluetooth.library"]
    m_bsdsocket_library["bsdsocket.library"]
    m_btaudio_device["btaudio.device"]
    m_bthid_device["bthid.device"]
    m_chip_vcodec["chip.vcodec"]
    m_clipboard_device["clipboard.device"]
    m_clock_docklet["clock.docklet"]
    m_command_image["command.image"]
    m_commodities_library["commodities.library"]
    m_compression_library["compression.library"]
    m_crypto_library["crypto.library"]
    m_css_library["css.library"]
    m_cyw43455_device["cyw43455.device"]
    m_cyw43455bt_device["cyw43455bt.device"]
    m_datatype_classes["datatype classes"]
    m_datatypes_library["datatypes.library"]
    m_disk_device["disk.device"]
    m_diskfont_library["diskfont.library"]
    m_dma_resource["dma.resource"]
    m_dos_library["dos.library"]
    m_dts_acodec["dts.acodec"]
    m_ecm_device["ecm.device"]
    m_emac_device["emac.device"]
    m_esp32s3wifi_device["esp32s3wifi.device"]
    m_expander_resource["expander.resource"]
    m_facet_library["facet.library"]
    m_fat_handler["fat-handler"]
    m_filter_library["filter.library"]
    m_flac_acodec["flac.acodec"]
    m_flash_device["flash.device"]
    m_ftdi_device["ftdi.device"]
    m_gadget_classes["gadget classes"]
    m_gpio_resource["gpio.resource"]
    m_graphics_library["graphics.library"]
    m_h264_vcodec["h264.vcodec"]
    m_hevc_vcodec["hevc.vcodec"]
    m_hid_device["hid.device"]
    m_hid_library["hid.library"]
    m_html_library["html.library"]
    m_http_library["http.library"]
    m_icon_library["icon.library"]
    m_iffparse_library["iffparse.library"]
    m_input_device["input.device"]
    m_intelnet_device["intelnet.device"]
    m_intuition_library["intuition.library"]
    m_json_library["json.library"]
    m_keyboard_device["keyboard.device"]
    m_keymap_library["keymap.library"]
    m_layers_library["layers.library"]
    m_libc_library["libc.library"]
    m_locale_library["locale.library"]
    m_media_library["media.library"]
    m_mkv_container["mkv.container"]
    m_modbus_library["modbus.library"]
    m_mouse_device["mouse.device"]
    m_mp3_acodec["mp3.acodec"]
    m_mt7922_device["mt7922.device"]
    m_network_docklet["network.docklet"]
    m_numeral_library["numeral.library"]
    m_nvme_device["nvme.device"]
    m_ogg_container["ogg.container"]
    m_openeth_device["openeth.device"]
    m_opus_acodec["opus.acodec"]
    m_pci_library["pci.library"]
    m_platform_resource["platform.resource"]
    m_posfs_handler["posfs-handler"]
    m_rdb_library["rdb.library"]
    m_realnet_device["realnet.device"]
    m_regexp_library["regexp.library"]
    m_rs485_device["rs485.device"]
    m_rta_library["rta.library"]
    m_rtg_library["rtg.library"]
    m_sdcard_device["sdcard.device"]
    m_serial_device["serial.device"]
    m_slip_device["slip.device"]
    m_smb_handler["smb-handler"]
    m_sqlite_library["sqlite.library"]
    m_ssh_device["ssh.device"]
    m_telnet_device["telnet.device"]
    m_timer_device["timer.device"]
    m_tls_library["tls.library"]
    m_truetype_library["truetype.library"]
    m_truetypeshaping_library["truetypeshaping.library"]
    m_uac_device["uac.device"]
    m_unicode_library["unicode.library"]
    m_update_library["update.library"]
    m_usb_library["usb.library"]
    m_usbotg_device["usbotg.device"]
    m_usbport_resource["usbport.resource"]
    m_usbserial_device["usbserial.device"]
    m_v3d_fdriver["v3d.fdriver"]
    m_vector_library["vector.library"]
    m_video_resource["video.resource"]
    m_videocodec_library["videocodec.library"]
    m_videoencode_library["videoencode.library"]
    m_videoparse_library["videoparse.library"]
    m_vorbis_acodec["vorbis.acodec"]
    m_vp9_vcodec["vp9.vcodec"]
    m_wav_acodec["wav.acodec"]
    m_wpa_library["wpa.library"]
    m_xhci_device["xhci.device"]

    m_aac_acodec --> m_media_library
    m_ac3_acodec --> m_media_library
    m_acm_device --> m_timer_device
    m_acm_device --> m_usb_library
    m_aic8800_device --> m_dos_library
    m_aic8800_device --> m_sqlite_library
    m_aic8800_device --> m_timer_device
    m_aic8800_device --> m_usb_library
    m_aic8800_device --> m_wpa_library
    m_anvil_library --> m_battery_resource
    m_anvil_library --> m_command_image
    m_anvil_library --> m_datatypes_library
    m_anvil_library --> m_diskfont_library
    m_anvil_library --> m_dos_library
    m_anvil_library --> m_gadget_classes
    m_anvil_library --> m_graphics_library
    m_anvil_library --> m_icon_library
    m_anvil_library --> m_intuition_library
    m_anvil_library --> m_layers_library
    m_anvil_library --> m_platform_resource
    m_anvil_library --> m_sqlite_library
    m_anvil_library --> m_timer_device
    m_anvil_library --> m_unicode_library
    m_asl_library -.-> m_anvil_library
    m_asl_library --> m_diskfont_library
    m_asl_library --> m_dos_library
    m_asl_library --> m_gadget_classes
    m_asl_library --> m_graphics_library
    m_asl_library --> m_intuition_library
    m_asl_library --> m_rtg_library
    m_audiocodec_library --> m_compression_library
    m_audiocodec_library --> m_dos_library
    m_audiocodec_library --> m_media_library
    m_av1_vcodec --> m_videoencode_library
    m_av1_vcodec --> m_videoparse_library
    m_battery_docklet --> m_battery_resource
    m_bluetooth_device --> m_bluetooth_library
    m_bluetooth_device --> m_dos_library
    m_bluetooth_device --> m_timer_device
    m_bluetooth_device --> m_usb_library
    m_bluetooth_library --> m_crypto_library
    m_bluetooth_library --> m_dos_library
    m_bluetooth_library --> m_sqlite_library
    m_bluetooth_library --> m_timer_device
    m_bsdsocket_library -.-> m_aic8800_device
    m_bsdsocket_library --> m_crypto_library
    m_bsdsocket_library --> m_dos_library
    m_bsdsocket_library -.-> m_esp32s3wifi_device
    m_bsdsocket_library -.-> m_openeth_device
    m_bsdsocket_library -.-> m_slip_device
    m_bsdsocket_library --> m_timer_device
    m_btaudio_device --> m_bluetooth_library
    m_btaudio_device --> m_keyboard_device
    m_btaudio_device --> m_rta_library
    m_btaudio_device --> m_timer_device
    m_bthid_device --> m_bluetooth_library
    m_bthid_device --> m_hid_library
    m_chip_vcodec --> m_rtg_library
    m_chip_vcodec --> m_video_resource
    m_chip_vcodec --> m_videoencode_library
    m_chip_vcodec --> m_videoparse_library
    m_clipboard_device --> m_dos_library
    m_clock_docklet --> m_dos_library
    m_commodities_library --> m_input_device
    m_commodities_library --> m_keymap_library
    m_compression_library --> m_platform_resource
    m_crypto_library --> m_dma_resource
    m_crypto_library --> m_platform_resource
    m_crypto_library --> m_sqlite_library
    m_crypto_library --> m_timer_device
    m_css_library --> m_numeral_library
    m_cyw43455_device --> m_dos_library
    m_cyw43455_device --> m_sqlite_library
    m_cyw43455_device --> m_timer_device
    m_cyw43455_device --> m_wpa_library
    m_cyw43455bt_device --> m_bluetooth_library
    m_cyw43455bt_device --> m_dos_library
    m_cyw43455bt_device --> m_timer_device
    m_datatypes_library -.-> m_datatype_classes
    m_datatypes_library --> m_dos_library
    m_datatypes_library --> m_graphics_library
    m_datatypes_library --> m_iffparse_library
    m_datatypes_library --> m_intuition_library
    m_disk_device --> m_dos_library
    m_disk_device -.-> m_input_device
    m_disk_device -.-> m_rdb_library
    m_disk_device --> m_sqlite_library
    m_disk_device --> m_timer_device
    m_disk_device --> m_usb_library
    m_diskfont_library --> m_compression_library
    m_diskfont_library --> m_dos_library
    m_diskfont_library --> m_graphics_library
    m_diskfont_library --> m_sqlite_library
    m_diskfont_library --> m_truetype_library
    m_diskfont_library --> m_truetypeshaping_library
    m_dts_acodec --> m_media_library
    m_ecm_device --> m_dos_library
    m_ecm_device --> m_timer_device
    m_ecm_device --> m_usb_library
    m_emac_device --> m_timer_device
    m_esp32s3wifi_device --> m_crypto_library
    m_esp32s3wifi_device --> m_timer_device
    m_esp32s3wifi_device --> m_wpa_library
    m_facet_library --> m_dos_library
    m_facet_library --> m_graphics_library
    m_facet_library --> m_intuition_library
    m_facet_library --> m_layers_library
    m_facet_library --> m_rtg_library
    m_facet_library --> m_timer_device
    m_fat_handler --> m_dos_library
    m_fat_handler --> m_input_device
    m_fat_handler -.-> m_sdcard_device
    m_fat_handler --> m_sqlite_library
    m_fat_handler -.-> m_timer_device
    m_fat_handler --> m_unicode_library
    m_filter_library --> m_bsdsocket_library
    m_filter_library --> m_timer_device
    m_flac_acodec --> m_media_library
    m_ftdi_device --> m_timer_device
    m_ftdi_device --> m_usb_library
    m_h264_vcodec --> m_videoencode_library
    m_h264_vcodec --> m_videoparse_library
    m_hevc_vcodec --> m_videoencode_library
    m_hevc_vcodec --> m_videoparse_library
    m_hid_device --> m_hid_library
    m_hid_device --> m_usb_library
    m_hid_library --> m_keyboard_device
    m_hid_library --> m_mouse_device
    m_html_library --> m_css_library
    m_html_library --> m_datatypes_library
    m_html_library --> m_diskfont_library
    m_html_library --> m_dos_library
    m_html_library --> m_graphics_library
    m_html_library --> m_locale_library
    m_html_library --> m_numeral_library
    m_html_library --> m_regexp_library
    m_html_library --> m_sqlite_library
    m_html_library --> m_timer_device
    m_html_library --> m_truetype_library
    m_html_library --> m_truetypeshaping_library
    m_html_library --> m_unicode_library
    m_html_library --> m_vector_library
    m_http_library --> m_compression_library
    m_http_library --> m_tls_library
    m_icon_library --> m_compression_library
    m_icon_library --> m_datatypes_library
    m_icon_library --> m_dos_library
    m_icon_library --> m_sqlite_library
    m_iffparse_library --> m_clipboard_device
    m_iffparse_library --> m_dos_library
    m_intelnet_device --> m_pci_library
    m_intelnet_device --> m_timer_device
    m_json_library --> m_dos_library
    m_json_library --> m_numeral_library
    m_libc_library --> m_bsdsocket_library
    m_libc_library --> m_dos_library
    m_libc_library --> m_timer_device
    m_libc_library --> m_unicode_library
    m_locale_library --> m_dos_library
    m_locale_library --> m_sqlite_library
    m_locale_library --> m_unicode_library
    m_media_library --> m_compression_library
    m_media_library --> m_dos_library
    m_media_library --> m_sqlite_library
    m_mkv_container --> m_compression_library
    m_mkv_container --> m_sqlite_library
    m_modbus_library --> m_bsdsocket_library
    m_modbus_library --> m_dos_library
    m_modbus_library --> m_rs485_device
    m_mp3_acodec --> m_media_library
    m_mt7922_device --> m_dos_library
    m_mt7922_device --> m_locale_library
    m_mt7922_device --> m_pci_library
    m_mt7922_device --> m_sqlite_library
    m_mt7922_device --> m_timer_device
    m_mt7922_device --> m_wpa_library
    m_network_docklet --> m_bsdsocket_library
    m_network_docklet --> m_dos_library
    m_nvme_device --> m_dos_library
    m_nvme_device --> m_pci_library
    m_nvme_device --> m_timer_device
    m_ogg_container --> m_compression_library
    m_openeth_device --> m_timer_device
    m_opus_acodec --> m_media_library
    m_pci_library --> m_timer_device
    m_posfs_handler --> m_dos_library
    m_posfs_handler -.-> m_flash_device
    m_posfs_handler --> m_input_device
    m_posfs_handler -.-> m_sdcard_device
    m_posfs_handler --> m_sqlite_library
    m_posfs_handler --> m_timer_device
    m_rdb_library -.-> m_disk_device
    m_rdb_library --> m_dos_library
    m_rdb_library -.-> m_flash_device
    m_rdb_library -.-> m_sdcard_device
    m_realnet_device --> m_pci_library
    m_realnet_device --> m_timer_device
    m_regexp_library --> m_unicode_library
    m_rs485_device --> m_gpio_resource
    m_rs485_device --> m_timer_device
    m_sdcard_device --> m_dma_resource
    m_sdcard_device --> m_dos_library
    m_sdcard_device --> m_expander_resource
    m_sdcard_device --> m_gpio_resource
    m_sdcard_device -.-> m_input_device
    m_sdcard_device -.-> m_rdb_library
    m_sdcard_device --> m_timer_device
    m_slip_device --> m_serial_device
    m_slip_device --> m_timer_device
    m_slip_device -.-> m_usbserial_device
    m_smb_handler --> m_bsdsocket_library
    m_smb_handler --> m_crypto_library
    m_smb_handler --> m_dos_library
    m_smb_handler --> m_sqlite_library
    m_smb_handler --> m_timer_device
    m_smb_handler --> m_unicode_library
    m_sqlite_library --> m_dos_library
    m_sqlite_library --> m_libc_library
    m_ssh_device --> m_bsdsocket_library
    m_ssh_device --> m_crypto_library
    m_ssh_device --> m_sqlite_library
    m_ssh_device --> m_timer_device
    m_telnet_device --> m_bsdsocket_library
    m_tls_library -.-> m_bsdsocket_library
    m_tls_library --> m_crypto_library
    m_tls_library --> m_dos_library
    m_tls_library --> m_sqlite_library
    m_truetype_library --> m_compression_library
    m_truetypeshaping_library --> m_truetype_library
    m_truetypeshaping_library --> m_unicode_library
    m_uac_device --> m_rta_library
    m_uac_device --> m_usb_library
    m_update_library --> m_bsdsocket_library
    m_update_library --> m_dos_library
    m_update_library --> m_http_library
    m_update_library --> m_rdb_library
    m_usb_library -.-> m_aic8800_device
    m_usb_library -.-> m_disk_device
    m_usb_library --> m_dos_library
    m_usb_library -.-> m_hid_device
    m_usb_library --> m_timer_device
    m_usb_library --> m_usbotg_device
    m_usb_library --> m_xhci_device
    m_usbotg_device --> m_expander_resource
    m_usbotg_device --> m_gpio_resource
    m_usbotg_device --> m_timer_device
    m_usbotg_device --> m_usbport_resource
    m_v3d_fdriver --> m_dos_library
    m_videocodec_library --> m_audiocodec_library
    m_videocodec_library --> m_dos_library
    m_videocodec_library --> m_media_library
    m_videocodec_library --> m_rtg_library
    m_vorbis_acodec --> m_media_library
    m_vp9_vcodec --> m_videoparse_library
    m_wav_acodec --> m_media_library
    m_wpa_library --> m_crypto_library
    m_wpa_library --> m_sqlite_library
    m_xhci_device --> m_pci_library
    m_xhci_device --> m_timer_device

    classDef lib fill:#dbeafe,stroke:#2563eb,color:#111827
    class m_aac_acodec,m_ac3_acodec,m_anvil_library,m_asl_library,m_audiocodec_library,m_av1_vcodec,m_battery_docklet,m_bluetooth_library,m_bsdsocket_library,m_chip_vcodec,m_clock_docklet,m_command_image,m_commodities_library,m_compression_library,m_crypto_library,m_css_library,m_datatypes_library,m_diskfont_library,m_dts_acodec,m_facet_library,m_filter_library,m_flac_acodec,m_h264_vcodec,m_hevc_vcodec,m_hid_library,m_html_library,m_http_library,m_icon_library,m_iffparse_library,m_json_library,m_libc_library,m_locale_library,m_media_library,m_mkv_container,m_modbus_library,m_mp3_acodec,m_network_docklet,m_numeral_library,m_ogg_container,m_opus_acodec,m_pci_library,m_rdb_library,m_regexp_library,m_sqlite_library,m_tls_library,m_truetype_library,m_truetypeshaping_library,m_update_library,m_usb_library,m_v3d_fdriver,m_vector_library,m_videocodec_library,m_videoencode_library,m_videoparse_library,m_vorbis_acodec,m_vp9_vcodec,m_wav_acodec,m_wpa_library lib
    classDef dev fill:#dcfce7,stroke:#16a34a,color:#111827
    class m_acm_device,m_aic8800_device,m_bluetooth_device,m_btaudio_device,m_bthid_device,m_clipboard_device,m_cyw43455_device,m_cyw43455bt_device,m_disk_device,m_ecm_device,m_emac_device,m_esp32s3wifi_device,m_ftdi_device,m_hid_device,m_intelnet_device,m_mt7922_device,m_nvme_device,m_openeth_device,m_realnet_device,m_rs485_device,m_sdcard_device,m_slip_device,m_ssh_device,m_telnet_device,m_uac_device,m_usbotg_device,m_xhci_device dev
    classDef hand fill:#fce7f3,stroke:#db2777,color:#111827
    class m_fat_handler,m_posfs_handler,m_smb_handler hand
    classDef cls fill:#ede9fe,stroke:#7c3aed,color:#111827
    class m_datatype_classes,m_gadget_classes cls
    classDef rom fill:#f3f4f6,stroke:#9ca3af,color:#374151
    class m_battery_resource,m_dma_resource,m_dos_library,m_expander_resource,m_flash_device,m_gpio_resource,m_graphics_library,m_input_device,m_intuition_library,m_keyboard_device,m_keymap_library,m_layers_library,m_mouse_device,m_platform_resource,m_rta_library,m_rtg_library,m_serial_device,m_timer_device,m_unicode_library,m_usbport_resource,m_usbserial_device,m_video_resource rom
```
<!-- modchart end -->

- **bsdsocket.library** opens the network device an interface is added
  with, as its file in `DEVS:NetInterfaces/` names it: openeth.device in
  QEMU, esp32s3wifi.device, emac.device or usb/aic8800.device on a board.
- **tls.library** opens no socket library of its own: a session runs over
  the caller's bsdsocket.library base and a socket the caller connected.
- **modbus.library** opens bsdsocket.library for Modbus TCP, and for RTU
  the device the caller names, rs485.device unless told otherwise.
- **rdb.library** opens the disk its caller names - flash.device or
  sdcard.device - and **fat-handler** the device in its mount entry,
  sdcard.device for `SD0:`.
- **sdcard.device** opens input.device to say when a card goes in or
  comes out.

## The classes

<!-- modchart classes -->
```mermaid
flowchart TB
    m_8svx_datatype["8svx.datatype"]
    m_animation_datatype["animation.datatype"]
    m_anvil_library["anvil.library"]
    m_ascii_datatype["ascii.datatype"]
    m_asl_library["asl.library"]
    m_audio_device["audio.device"]
    m_audiocodec_datatype["audiocodec.datatype"]
    m_audiocodec_library["audiocodec.library"]
    m_bmp_datatype["bmp.datatype"]
    m_calendar_gadget["calendar.gadget"]
    m_checkbox_gadget["checkbox.gadget"]
    m_chooser_gadget["chooser.gadget"]
    m_command_image["command.image"]
    m_compression_library["compression.library"]
    m_css_library["css.library"]
    m_cycle_gadget["cycle.gadget"]
    m_datatypes_library["datatypes.library"]
    m_diskfont_library["diskfont.library"]
    m_dos_library["dos.library"]
    m_facet_library["facet.library"]
    m_font_datatype["font.datatype"]
    m_fuelgauge_gadget["fuelgauge.gadget"]
    m_gif_datatype["gif.datatype"]
    m_gifanim_datatype["gifanim.datatype"]
    m_html_datatype["html.datatype"]
    m_html_library["html.library"]
    m_html1_datatype["html1.datatype"]
    m_ico_datatype["ico.datatype"]
    m_icon_library["icon.library"]
    m_iffparse_library["iffparse.library"]
    m_ilbm_datatype["ilbm.datatype"]
    m_input_device["input.device"]
    m_integer_gadget["integer.gadget"]
    m_intuition_library["intuition.library"]
    m_jpeg_datatype["jpeg.datatype"]
    m_jpeg_resource["jpeg.resource"]
    m_keyboard_gadget["keyboard.gadget"]
    m_keymap_library["keymap.library"]
    m_layers_library["layers.library"]
    m_listbrowser_gadget["listbrowser.gadget"]
    m_listview_gadget["listview.gadget"]
    m_locale_library["locale.library"]
    m_lottie_datatype["lottie.datatype"]
    m_markdown_datatype["markdown.datatype"]
    m_markdown2_datatype["markdown2.datatype"]
    m_media_image["media.image"]
    m_model_datatype["model.datatype"]
    m_motion_library["motion.library"]
    m_numeral_library["numeral.library"]
    m_obj_datatype["obj.datatype"]
    m_palette_gadget["palette.gadget"]
    m_picture_datatype["picture.datatype"]
    m_png_datatype["png.datatype"]
    m_ribbon_gadget["ribbon.gadget"]
    m_scroller_gadget["scroller.gadget"]
    m_scrollgroup_gadget["scrollgroup.gadget"]
    m_sound_datatype["sound.datatype"]
    m_spinner_gadget["spinner.gadget"]
    m_string_gadget["string.gadget"]
    m_svg_datatype["svg.datatype"]
    m_tapedeck_gadget["tapedeck.gadget"]
    m_text_datatype["text.datatype"]
    m_text_gadget["text.gadget"]
    m_textedit_gadget["textedit.gadget"]
    m_timer_device["timer.device"]
    m_toolbutton_gadget["toolbutton.gadget"]
    m_truetype_library["truetype.library"]
    m_truetypeshaping_library["truetypeshaping.library"]
    m_unicode_library["unicode.library"]
    m_vector_library["vector.library"]
    m_videocodec_datatype["videocodec.datatype"]
    m_videocodec_library["videocodec.library"]
    m_webp_datatype["webp.datatype"]
    m_webpanim_datatype["webpanim.datatype"]

    m_8svx_datatype --> m_dos_library
    m_8svx_datatype --> m_iffparse_library
    m_8svx_datatype --> m_sound_datatype
    m_animation_datatype --> m_datatypes_library
    m_animation_datatype --> m_dos_library
    m_animation_datatype --> m_motion_library
    m_animation_datatype --> m_timer_device
    m_anvil_library --> m_checkbox_gadget
    m_anvil_library --> m_fuelgauge_gadget
    m_anvil_library --> m_integer_gadget
    m_anvil_library --> m_ribbon_gadget
    m_anvil_library --> m_scroller_gadget
    m_anvil_library --> m_string_gadget
    m_anvil_library --> m_text_gadget
    m_anvil_library --> m_textedit_gadget
    m_anvil_library --> m_toolbutton_gadget
    m_ascii_datatype --> m_dos_library
    m_ascii_datatype --> m_iffparse_library
    m_ascii_datatype --> m_text_datatype
    m_asl_library --> m_checkbox_gadget
    m_asl_library --> m_cycle_gadget
    m_asl_library --> m_listview_gadget
    m_asl_library --> m_palette_gadget
    m_asl_library --> m_scroller_gadget
    m_asl_library --> m_string_gadget
    m_asl_library --> m_text_gadget
    m_audiocodec_datatype --> m_audiocodec_library
    m_audiocodec_datatype --> m_dos_library
    m_audiocodec_datatype --> m_sound_datatype
    m_bmp_datatype --> m_dos_library
    m_bmp_datatype --> m_picture_datatype
    m_calendar_gadget --> m_dos_library
    m_chooser_gadget --> m_layers_library
    m_font_datatype --> m_diskfont_library
    m_font_datatype --> m_dos_library
    m_font_datatype --> m_picture_datatype
    m_fuelgauge_gadget --> m_motion_library
    m_gif_datatype --> m_dos_library
    m_gif_datatype --> m_picture_datatype
    m_gifanim_datatype --> m_animation_datatype
    m_gifanim_datatype --> m_dos_library
    m_html_datatype --> m_asl_library
    m_html_datatype --> m_datatypes_library
    m_html_datatype --> m_dos_library
    m_html_datatype --> m_html_library
    m_html_datatype --> m_iffparse_library
    m_html_datatype --> m_keymap_library
    m_html1_datatype --> m_dos_library
    m_html1_datatype --> m_text_datatype
    m_ico_datatype --> m_datatypes_library
    m_ico_datatype --> m_dos_library
    m_ico_datatype --> m_picture_datatype
    m_ilbm_datatype --> m_dos_library
    m_ilbm_datatype --> m_iffparse_library
    m_ilbm_datatype --> m_picture_datatype
    m_integer_gadget --> m_string_gadget
    m_intuition_library --> m_keyboard_gadget
    m_intuition_library --> m_scroller_gadget
    m_jpeg_datatype --> m_dos_library
    m_jpeg_datatype --> m_jpeg_resource
    m_jpeg_datatype --> m_picture_datatype
    m_keyboard_gadget --> m_input_device
    m_keyboard_gadget --> m_keymap_library
    m_listbrowser_gadget --> m_scroller_gadget
    m_listview_gadget --> m_motion_library
    m_listview_gadget --> m_scroller_gadget
    m_lottie_datatype --> m_animation_datatype
    m_lottie_datatype --> m_dos_library
    m_lottie_datatype --> m_vector_library
    m_markdown_datatype --> m_dos_library
    m_markdown_datatype --> m_html_datatype
    m_markdown2_datatype --> m_dos_library
    m_markdown2_datatype --> m_text_datatype
    m_model_datatype --> m_datatypes_library
    m_model_datatype --> m_dos_library
    m_model_datatype --> m_facet_library
    m_model_datatype --> m_timer_device
    m_obj_datatype --> m_datatypes_library
    m_obj_datatype --> m_dos_library
    m_obj_datatype --> m_model_datatype
    m_obj_datatype --> m_numeral_library
    m_picture_datatype --> m_datatypes_library
    m_picture_datatype --> m_iffparse_library
    m_png_datatype --> m_compression_library
    m_png_datatype --> m_dos_library
    m_png_datatype --> m_picture_datatype
    m_ribbon_gadget --> m_command_image
    m_ribbon_gadget --> m_layers_library
    m_ribbon_gadget --> m_toolbutton_gadget
    m_scroller_gadget --> m_motion_library
    m_scrollgroup_gadget --> m_scroller_gadget
    m_sound_datatype --> m_audio_device
    m_sound_datatype --> m_datatypes_library
    m_sound_datatype --> m_dos_library
    m_sound_datatype --> m_timer_device
    m_spinner_gadget --> m_motion_library
    m_svg_datatype --> m_compression_library
    m_svg_datatype --> m_css_library
    m_svg_datatype --> m_datatypes_library
    m_svg_datatype --> m_diskfont_library
    m_svg_datatype --> m_dos_library
    m_svg_datatype --> m_html_library
    m_svg_datatype --> m_locale_library
    m_svg_datatype --> m_numeral_library
    m_svg_datatype --> m_picture_datatype
    m_svg_datatype --> m_truetype_library
    m_svg_datatype --> m_truetypeshaping_library
    m_svg_datatype --> m_unicode_library
    m_svg_datatype --> m_vector_library
    m_tapedeck_gadget --> m_media_image
    m_text_datatype --> m_datatypes_library
    m_text_datatype --> m_diskfont_library
    m_text_datatype --> m_dos_library
    m_text_datatype --> m_iffparse_library
    m_text_gadget --> m_diskfont_library
    m_text_gadget --> m_motion_library
    m_textedit_gadget --> m_keymap_library
    m_textedit_gadget --> m_scroller_gadget
    m_toolbutton_gadget --> m_icon_library
    m_toolbutton_gadget --> m_layers_library
    m_videocodec_datatype --> m_datatypes_library
    m_videocodec_datatype --> m_dos_library
    m_videocodec_datatype --> m_timer_device
    m_videocodec_datatype --> m_videocodec_library
    m_webp_datatype --> m_dos_library
    m_webp_datatype --> m_picture_datatype
    m_webpanim_datatype --> m_animation_datatype
    m_webpanim_datatype --> m_dos_library

    classDef lib fill:#dbeafe,stroke:#2563eb,color:#111827
    class m_anvil_library,m_asl_library,m_audiocodec_library,m_command_image,m_compression_library,m_css_library,m_datatypes_library,m_diskfont_library,m_facet_library,m_html_library,m_icon_library,m_iffparse_library,m_locale_library,m_media_image,m_numeral_library,m_truetype_library,m_truetypeshaping_library,m_vector_library,m_videocodec_library lib
    classDef cls fill:#ede9fe,stroke:#7c3aed,color:#111827
    class m_8svx_datatype,m_animation_datatype,m_ascii_datatype,m_audiocodec_datatype,m_bmp_datatype,m_calendar_gadget,m_checkbox_gadget,m_chooser_gadget,m_cycle_gadget,m_font_datatype,m_fuelgauge_gadget,m_gif_datatype,m_gifanim_datatype,m_html_datatype,m_html1_datatype,m_ico_datatype,m_ilbm_datatype,m_integer_gadget,m_jpeg_datatype,m_keyboard_gadget,m_listbrowser_gadget,m_listview_gadget,m_lottie_datatype,m_markdown_datatype,m_markdown2_datatype,m_model_datatype,m_obj_datatype,m_palette_gadget,m_picture_datatype,m_png_datatype,m_ribbon_gadget,m_scroller_gadget,m_scrollgroup_gadget,m_sound_datatype,m_spinner_gadget,m_string_gadget,m_svg_datatype,m_tapedeck_gadget,m_text_datatype,m_text_gadget,m_textedit_gadget,m_toolbutton_gadget,m_videocodec_datatype,m_webp_datatype,m_webpanim_datatype cls
    classDef rom fill:#f3f4f6,stroke:#9ca3af,color:#374151
    class m_audio_device,m_dos_library,m_input_device,m_intuition_library,m_jpeg_resource,m_keymap_library,m_layers_library,m_motion_library,m_timer_device,m_unicode_library rom
```
<!-- modchart end -->

- **A datatype class opens its superclass.** picture, text and animation
  are made on datatypes.library's own class; the file formats are made
  on them. datatypes.library opens the class a file's type names, and
  the class opens its superclass in turn.
- **Every gadget class opens intuition, graphics and utility.library**,
  through the class library they are built on
  ([`classlibrary.zig`](../libs/gadgets/classlibrary.zig)); its superclass
  is one of intuition's own (gadgetclass, buttongclass, groupgclass).
  The chart shows the classes that open something besides, and the ones
  asl.library uses; the others - slider, radiobutton, meter, arc and
  the rest - open those three alone.
- **intuition.library** opens keyboard.gadget for the on-screen keyboard,
  and **asl.library** builds its requesters from seven gadget classes.
