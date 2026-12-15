# Acer Control Center

Keyboard-light and fan controls for this Acer Aspire Lite AL15-52 on
CachyOS. The controls use the tested ACPI/WMI methods through the small
`acpi_call-dkms` module.

After a fresh OS installation, open a terminal in this folder and run:

```bash
./setup.sh
```

Then launch **Acer Control Center** from the app menu or run
`acer-control-center`. The [controls guide](CONTROLS.md) lists the GUI and
terminal commands. Setup installs dependencies, root-owned helpers, and Polkit
rules for the active local account. It does not install Clevo drivers or edit
Hyprland keybindings.

The GUI lets you scroll or drag the keyboard-light slider (0–5), toggle
automatic fan control, and choose a temporary manual fan level (70–100%).
Manual fan control falls back to Auto if the GUI stops renewing it.
