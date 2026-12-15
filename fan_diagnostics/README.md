# Fan diagnostics for Acer Aspire Lite AL15-52

## Collect a readable ACPI dump

Run `./collect_acpi.sh` as your normal user. It asks Polkit for permission to
read only the DSDT and SSDT firmware tables, then saves the binary tables,
disassembled text, and a short `fan-methods.md` in a private `/tmp` directory.
It **excludes the MSDM table**, which can contain a Windows product key. The
output is temporary and disappears when `/tmp` is cleared. Review it before
sharing; other ACPI tables may still contain machine-specific details.

## Read fan information

Run `./read_fan_info.sh` as your normal user. It calls only the three fan-info
getters confirmed in this machine's DSDT (`0x63`, `0x64`, `0x6E`). Polkit asks for
authorization because this uses `/proc/acpi/call`. It prints the raw value,
its three bytes, and a TUXEDO-style interpretation of the reported fan level
and temperature. TUXEDO's code treats the high byte as a temperature in °C,
the low byte as a speed level on a 0–255 scale, and a temperature of 0 or 1 as
an unavailable fan channel. This is **not measured RPM**. The script does not
send fan speed or mode commands.

Observed once on 26 October 2026:

```text
0x63 0x2e2666
0x64 0x10100
0x6E 0x100
```

The first sample decodes to a reported fan-1 level of 40% and 46°C. A later
sample returned `0x2f2672` (45%, 47°C). Channels 2 and 3 appear unavailable.

Linux currently exposes no `fan*_input` RPM sensor or `pwm*` fan control on
this laptop. The standard kernel interface names are documented in the
[Linux hwmon sysfs guide](https://docs.kernel.org/hwmon/sysfs-interface.html).
The getter names come from the
[TUXEDO Clevo interface definitions](https://github.com/tuxedocomputers/tuxedo-drivers/blob/main/src/clevo_interfaces.h).
The byte interpretation comes from
[TUXEDO Control Center's Clevo decoding](https://github.com/tuxedocomputers/tuxedo-control-center/blob/master/src/native-lib/tuxedo_io_lib/tuxedo_io_api.hh).

## Five-second control test

`./test_fan_control.sh` defaults to a dry run that only prints its steps. The
`--run` mode requests the
maximum for all four firmware slots for five seconds, reads fan 1 again, and
returns all slots to automatic control. A separate systemd timer also sends the
automatic-mode command after 20 seconds. This test ran twice on 27 October 2026:
fan 1's reported level changed from 31% to 100% on both runs, the immediate
automatic-mode restore returned `0x69`, and both backup restore services
completed successfully. The owner confirmed hearing the fan on the second run.
The readout is a firmware-reported level, not measured RPM.

## Fan control

`./fan_control.sh status` reads fan 1's reported level and temperature.
`./fan_control.sh max` requests maximum fan level until `auto` returns control
to the laptop firmware. `./fan_control.sh set 80` selects a temporary manual
level; permitted values are 70, 75, 80, 85, 90, 95, and 100 percent. An
independent systemd timer restores Auto after 45 seconds unless another `set`
renews the setting. At a firmware-reported fan temperature of 75°C or more,
manual levels below 100% are rejected and Auto is selected.

The [Python/Tk GUI](../gui/acer_control_center.py) provides keyboard and fan
sliders with mouse-wheel support and an **Automatic fan control** toggle. The
GUI renews a manual fan setting every 20 seconds and selects Auto on close.
If it stops unexpectedly, the timer provides the fallback. Opening the GUI
also selects Auto first. These controls change fan level, not CPU power mode.

Run [setup.sh](../setup.sh) to install the GUI, CLI wrappers, root-owned
helpers, and Polkit rules. The active local account can run `acer-fan` and
`acer-kbd` without `sudo` or a password. No Hyprland keybindings are changed.
See the [short controls guide](../CONTROLS.md). The manual 80% command was
tested on this laptop: the firmware reported 80%, and the 45-second timer
returned it to Auto, after which it reported 31%.
