# Acer Aspire Lite AL15-52 controls

## Fresh CachyOS installation

From this project folder, run the setup as your normal desktop user:

```bash
./setup.sh
```

It prompts once for administrator authorization to install `acpi_call-dkms`,
DKMS, headers matching the running kernel, Python/Tk, root-owned control
helpers, and narrow Polkit rules.
It installs an **Acer Control Center** app launcher. Re-running it is safe.
It does not install Clevo drivers or change Hyprland keybindings.

## GUI

Open **Acer Control Center** from your app launcher, or run:

```bash
acer-control-center
```

Scroll over or drag the keyboard slider to choose brightness 0–5. The fan's
**Automatic fan control** toggle is on when the GUI opens. Turn it off to use
the fan slider at 70–100% in 5% steps. The GUI renews manual fan control while
open; the helper returns to Auto after 45 seconds if renewal stops. Closing the
GUI also restores Auto. Manual fan level does not change CPU performance mode.

## Terminal controls

These commands run without `sudo` or a password in your active local session:

```bash
acer-kbd on
acer-kbd off
acer-kbd up
acer-kbd down
acer-kbd set 3
acer-kbd status

acer-fan max
acer-fan auto
acer-fan set 80
acer-fan status
```

`acer-fan max` remains selected until `auto` is run. `acer-fan set 80` is a
time-limited manual setting; it returns to Auto after 45 seconds unless the GUI
renews it. `status` shows a firmware-reported level and temperature, not RPM.
