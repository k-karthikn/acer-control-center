# Fan readout and firmware inspection — Acer Aspire Lite AL15-52

**Observed:** 26–27 October 2026, CachyOS kernel `7.3.0-4-cachyos`.

## What Linux shows directly

The current `hwmon` devices expose temperature sensors but no `fan*_input`
(RPM) or `pwm*` (fan control) file. The 14 cooling devices are named
`Processor`, `intel_powerclamp`, and `TCC Offset`; none is a fan speed control.
These are the standard names described by the
[Linux hwmon sysfs interface](https://docs.kernel.org/hwmon/sysfs-interface.html).

## What the laptop firmware exposes

We copied and disassembled the DSDT and SSDT ACPI tables. The DSDT's
`\_SB_.WMI_.WMBB` method explicitly routes commands `0x63`, `0x64`, and `0x6E`
to the `GCMD` getter. The branches request fan information from the embedded
controller. The DSDT also has `0x68` and `0x69` setter branches. We tested
these briefly on 27 October, as recorded below.

The getter names match [TUXEDO's Clevo driver definitions](https://github.com/tuxedocomputers/tuxedo-drivers/blob/main/src/clevo_interfaces.h).
We called each getter once and got:

| Command | Raw response | Interpretation |
| --- | --- | --- |
| `0x63` (fan 1) | `0x2e2666` | Reported speed level 40%; temperature 46°C. |
| `0x64` (fan 2) | `0x10100` | Channel appears unavailable. |
| `0x6E` (fan 3) | `0x100` | Channel appears unavailable. |

A later fan-1 read was `0x2f2672`, which decodes to a reported 45% level and
47°C. This decoding follows [TUXEDO Control Center's Clevo code](https://github.com/tuxedocomputers/tuxedo-control-center/blob/master/src/native-lib/tuxedo_io_lib/tuxedo_io_api.hh): high byte is the fan temperature, low byte is a 0–255 speed level, and temperature 0 or 1 marks an unavailable channel. **These values are not measured RPM.** We have not found an RPM sensor for this laptop.

## Reusable tools

- [`collect_acpi.sh`](../fan_diagnostics/collect_acpi.sh) copies only DSDT and
  SSDT tables to a private `/tmp` folder and disassembles them. It excludes
  the MSDM table, which may hold a Windows product key.
- [`summarize_acpi.py`](../fan_diagnostics/summarize_acpi.py) generates a readable
  `fan-methods.md` with the exact fan-related firmware branches and line numbers.
- [`read_fan_info.sh`](../fan_diagnostics/read_fan_info.sh) repeats only the three
  fan-info getters and prints the decoded level, temperature, and raw bytes.
- [`fan_control.sh`](../fan_diagnostics/fan_control.sh) provides `status`,
  persistent `max`, `auto`, and temporary 70–100% manual levels in 5% steps.
  It calls a root-owned helper through a narrow Polkit rule, so the active
  local account does not need `sudo` or a password. The helper follows the
  percentage-to-byte conversion in [TUXEDO Control Center's Clevo code](https://github.com/tuxedocomputers/tuxedo-control-center/blob/master/src/native-lib/tuxedo_io_lib/tuxedo_io_api.hh).

The collection script was run successfully on 27 October. Its output is in
`/tmp/acer-fan-acpi.cwOIeG7e/`, with the readable summary at
`/tmp/acer-fan-acpi.cwOIeG7e/fan-methods.md`. This `/tmp` directory is private
and may disappear after reboot. See [usage notes](../fan_diagnostics/README.md).

## Five-second fan-control test

With the owner's approval, we ran [`test_fan_control.sh`](../fan_diagnostics/test_fan_control.sh)
with `--run` twice on 27 October 2026. Each run scheduled a 20-second
automatic-mode restore before sending the maximum-level command. Both runs
returned the same readings:

```text
Fan 1: 31% reported level, 42°C (raw 0x2a2551)
Maximum level requested for five seconds.
Fan 1: 100% reported level, 42°C (raw 0x2a25ff)
Automatic fan mode response: 0x69
Automatic fan mode restored.
```

Both backup systemd restore services finished with `Result=success` and
`ExecMainStatus=0`. Thus, command `0x68` changed the reported fan-1 level to
100%, and command `0x69` acknowledged the return to automatic control. The
owner did not notice a physical change on the first run, then confirmed hearing
the fan after the second run. This supports that the command changed the
physical fan's behavior, although we have no RPM measurement. We have not
tested intermediate manual levels or long-term fan control.

We also tested the final `fan_control.sh` commands: `status` read 35% at 43°C;
`max` read back 100% at 43°C; and `auto` acknowledged the restore. This was a
brief verification, not a long-term manual-mode test.

On 27 October we installed the updated fan control: source
[`acer-fan-control`](../fan_diagnostics/acer-fan-control) at
`/usr/local/libexec/acer-fan-control` (root-owned, executable), and source
[`50-acer-fan-control.rules`](../fan_diagnostics/50-acer-fan-control.rules) at
`/etc/polkit-1/rules.d/50-acer-fan-control.rules` (root-owned). The rule
authorizes only the active local `karthi` account to run that exact helper as
root. The helper checks the laptop model and accepts only `status`, `max`, or
`auto`. The user-facing `fan_control.sh` now invokes this helper through
`pkexec`.

Verification without `sudo` or a password prompt: `status` returned 31% at
43°C; `max` returned 100% at 43°C; `auto` acknowledged automatic mode; a final
`status` returned 31% at 43°C. The installed helper rejected `normal` with a
usage error. No Hyprland shortcuts were changed. See the
[short controls guide](../CONTROLS.md).

The later GUI work added `set 70` through `set 100` in 5% steps. A manual set
schedules an independent 45-second return to Auto before writing the speed.
The GUI renews the setting every 20 seconds while open, selects Auto on close,
and exposes an Auto toggle. The helper refuses manual levels below 100% when
the firmware-reported fan temperature is at least 75°C. The GUI and CLI do not
change CPU power mode.

On this laptop, `set 80` returned `Fan 1: 80% reported level, 43°C (raw
0x2b25cc)`. The scheduled restore service completed with `Result=success`
and exit status 0; the next read was 31% at 42°C. The installed GUI was opened
and its keyboard slider and fan Auto toggle were exercised; afterward the
keyboard light was back at 1/5 and the fan reported 31% in Auto. The installer
ran successfully twice, including a second run with all packages already
installed. The only newly needed package on this installation was `tk`.

## Current conclusion

We can read one fan's firmware-reported level and temperature, select maximum,
or use a time-limited manual setting from 70% to 100%. The owner heard the fan
change during a maximum-level test. We cannot report RPM. The final test left
the fan in automatic mode. [setup.sh](../setup.sh) installs the controls and
Python GUI on a fresh CachyOS installation.
