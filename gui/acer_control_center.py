#!/usr/bin/python
"""Small keyboard-light and fan panel for the Acer Aspire Lite AL15-52."""

from __future__ import annotations

import re
import subprocess
import tkinter as tk
from concurrent.futures import ThreadPoolExecutor
from tkinter import ttk


KBD = "/usr/local/bin/acer-kbd"
FAN = "/usr/local/bin/acer-fan"
FAN_MIN = 70
FAN_MAX = 100
FAN_STEP = 5
FAN_RENEW_MS = 20_000  # The root helper restores Auto after 45 seconds.


class ControlCenter:
    def __init__(self) -> None:
        self.root = tk.Tk()
        self.root.title("Acer Control Center")
        self.root.geometry("500x440")
        self.root.minsize(460, 400)
        self.root.configure(bg="#17212b")
        self.root.protocol("WM_DELETE_WINDOW", self.close)

        self.workers = ThreadPoolExecutor(max_workers=1)
        self.closing = False
        self.updating_light = False
        self.light_job: str | None = None
        self.fan_job: str | None = None
        self.renew_job: str | None = None
        self.refresh_job: str | None = None
        self.manual_percent = 80

        self.auto_enabled = tk.BooleanVar(value=True)
        self.light_value = tk.StringVar(value="Reading level…")
        self.fan_value = tk.StringVar(value="Reading fan…")
        self.fan_target = tk.StringVar(value="80% manual target")
        self.message = tk.StringVar(value="Opening the panel selects automatic fan control.")

        self.build_ui()
        # Establish a known mode; opening the panel deliberately selects Auto.
        self.run_command([FAN, "auto"], self.after_start_auto)

    def build_ui(self) -> None:
        style = ttk.Style(self.root)
        if "clam" in style.theme_names():
            style.theme_use("clam")
        style.configure("Panel.TFrame", background="#17212b")
        style.configure("Card.TFrame", background="#22313d")
        style.configure("Title.TLabel", background="#17212b", foreground="#f5f8fa", font=("Sans", 18, "bold"))
        style.configure("CardTitle.TLabel", background="#22313d", foreground="#f5f8fa", font=("Sans", 12, "bold"))
        style.configure("CardText.TLabel", background="#22313d", foreground="#cbd7df", font=("Sans", 10))
        style.configure("Hint.TLabel", background="#17212b", foreground="#b3c3ce", font=("Sans", 9))
        style.configure("Auto.TCheckbutton", background="#22313d", foreground="#f5f8fa", font=("Sans", 10))
        style.map("Auto.TCheckbutton", background=[("active", "#22313d")], foreground=[("active", "#f5f8fa")])

        outer = ttk.Frame(self.root, style="Panel.TFrame", padding=18)
        outer.pack(expand=True, padx=18, pady=18)
        ttk.Label(outer, text="Acer Control Center", style="Title.TLabel").pack(anchor="w", pady=(0, 12))

        light_card = ttk.Frame(outer, style="Card.TFrame", padding=14)
        light_card.pack(fill="x", pady=(0, 12))
        ttk.Label(light_card, text="Keyboard light", style="CardTitle.TLabel").pack(anchor="w")
        ttk.Label(light_card, textvariable=self.light_value, style="CardText.TLabel").pack(anchor="w", pady=(3, 4))
        self.light_scale = tk.Scale(
            light_card, from_=0, to=5, resolution=1, orient="horizontal",
            showvalue=True, length=360, command=self.light_changed,
            bg="#22313d", fg="#f5f8fa", troughcolor="#405665",
            highlightthickness=0, activebackground="#62c7a7",
        )
        self.light_scale.pack(fill="x")
        self.bind_wheel(self.light_scale, 1, 0, 5)

        fan_card = ttk.Frame(outer, style="Card.TFrame", padding=14)
        fan_card.pack(fill="x", pady=(0, 12))
        ttk.Label(fan_card, text="Fan", style="CardTitle.TLabel").pack(anchor="w")
        ttk.Label(fan_card, textvariable=self.fan_value, style="CardText.TLabel").pack(anchor="w", pady=(3, 7))
        ttk.Checkbutton(
            fan_card, text="Automatic fan control", variable=self.auto_enabled,
            command=self.auto_changed, style="Auto.TCheckbutton",
        ).pack(anchor="w", pady=(0, 5))
        ttk.Label(fan_card, textvariable=self.fan_target, style="CardText.TLabel").pack(anchor="w")
        self.fan_scale = tk.Scale(
            fan_card, from_=FAN_MIN, to=FAN_MAX, resolution=FAN_STEP,
            orient="horizontal", showvalue=True, length=360,
            command=self.fan_changed, bg="#22313d", fg="#f5f8fa",
            troughcolor="#405665", highlightthickness=0,
            activebackground="#62c7a7",
        )
        self.fan_scale.set(self.manual_percent)
        self.fan_scale.configure(state=tk.DISABLED)
        self.fan_scale.pack(fill="x")
        self.bind_wheel(self.fan_scale, FAN_STEP, FAN_MIN, FAN_MAX)

        ttk.Label(
            outer, text="Scroll over a slider or drag it. Manual fan: 70–100%; Auto handles lower levels.",
            style="Hint.TLabel", wraplength=460,
        ).pack(anchor="w", pady=(0, 5))
        ttk.Label(
            outer, text="Manual fan control returns to Auto if this app stops renewing it.",
            style="Hint.TLabel", wraplength=460,
        ).pack(anchor="w", pady=(0, 10))
        ttk.Label(outer, textvariable=self.message, style="Hint.TLabel", wraplength=460).pack(anchor="w")

    def bind_wheel(self, scale: tk.Scale, step: int, minimum: int, maximum: int) -> None:
        def wheel(event: tk.Event) -> str:
            if str(scale.cget("state")) == tk.DISABLED:
                return "break"
            direction = 1 if getattr(event, "delta", 0) > 0 or getattr(event, "num", 0) == 4 else -1
            value = max(minimum, min(maximum, int(scale.get()) + direction * step))
            scale.set(value)
            return "break"

        for name in ("<MouseWheel>", "<Button-4>", "<Button-5>"):
            scale.bind(name, wheel)

    def run_command(self, command: list[str], callback=None) -> None:
        if self.closing:
            return
        future = self.workers.submit(
            subprocess.run, command, text=True, capture_output=True, timeout=12, check=False,
        )

        def collect() -> None:
            if self.closing:
                return
            if not future.done():
                self.root.after(60, collect)
                return
            try:
                result = future.result()
            except (OSError, subprocess.TimeoutExpired) as error:
                self.message.set(str(error))
                if callback:
                    callback(False, "")
                return
            output = (result.stdout or result.stderr).strip()
            if result.returncode != 0:
                self.message.set(output or f"Command failed: {result.returncode}")
            if callback:
                callback(result.returncode == 0, output)

        self.root.after(60, collect)

    def after_start_auto(self, ok: bool, _output: str) -> None:
        if ok:
            self.message.set("Automatic fan control enabled.")
        self.refresh()

    def refresh(self) -> None:
        if self.closing:
            return
        self.run_command([KBD, "status"], self.show_light_status)
        self.run_command([FAN, "status"], self.show_fan_status)
        self.refresh_job = self.root.after(5_000, self.refresh)

    def show_light_status(self, ok: bool, output: str) -> None:
        if not ok:
            return
        match = re.search(r"\b([0-5])/5\b", output)
        if match:
            level = int(match.group(1))
            self.light_value.set(f"Level {level} of 5")
            if self.light_job is None:
                self.updating_light = True
                self.light_scale.set(level)
                self.updating_light = False

    def show_fan_status(self, ok: bool, output: str) -> None:
        if not ok:
            return
        match = re.search(r"Fan 1: (\d+)% reported level, (\d+)°C", output)
        if match:
            self.fan_value.set(f"Reported level {match.group(1)}% · {match.group(2)}°C")
            if not self.auto_enabled.get() and int(match.group(2)) >= 75:
                self.auto_enabled.set(True)
                self.auto_changed()
                self.message.set("Fan temperature reached 75°C; returned to Auto.")

    def light_changed(self, value: str) -> None:
        if self.updating_light or self.closing:
            return
        level = int(float(value))
        self.light_value.set(f"Level {level} of 5")
        if self.light_job is not None:
            self.root.after_cancel(self.light_job)
        self.light_job = self.root.after(200, self.send_light)

    def send_light(self) -> None:
        self.light_job = None
        level = int(self.light_scale.get())
        self.run_command([KBD, "set", str(level)], self.show_light_status)

    def fan_changed(self, value: str) -> None:
        if self.auto_enabled.get() or self.closing:
            return
        self.manual_percent = int(float(value))
        self.fan_target.set(f"{self.manual_percent}% manual target")
        if self.fan_job is not None:
            self.root.after_cancel(self.fan_job)
        self.fan_job = self.root.after(250, self.send_fan)

    def send_fan(self) -> None:
        self.fan_job = None
        if self.auto_enabled.get() or self.closing:
            return
        self.run_command([FAN, "set", str(self.manual_percent)], self.after_manual_set)

    def after_manual_set(self, ok: bool, output: str) -> None:
        if not ok:
            self.auto_enabled.set(True)
            self.fan_scale.configure(state=tk.DISABLED)
            self.cancel_renew()
            self.run_command([FAN, "auto"])
            return
        self.message.set(f"Manual fan target: {self.manual_percent}%. Auto is the fallback.")
        self.show_fan_status(True, output)
        self.cancel_renew()
        self.renew_job = self.root.after(FAN_RENEW_MS, self.renew_manual)

    def renew_manual(self) -> None:
        self.renew_job = None
        if not self.auto_enabled.get() and not self.closing:
            self.send_fan()

    def cancel_renew(self) -> None:
        if self.renew_job is not None:
            self.root.after_cancel(self.renew_job)
            self.renew_job = None

    def auto_changed(self) -> None:
        if self.auto_enabled.get():
            if self.fan_job is not None:
                self.root.after_cancel(self.fan_job)
                self.fan_job = None
            self.cancel_renew()
            self.fan_scale.configure(state=tk.DISABLED)
            self.run_command([FAN, "auto"], self.after_auto)
        else:
            self.fan_scale.configure(state=tk.NORMAL)
            self.manual_percent = int(self.fan_scale.get())
            self.fan_target.set(f"{self.manual_percent}% manual target")
            self.send_fan()

    def after_auto(self, ok: bool, _output: str) -> None:
        if ok:
            self.message.set("Automatic fan control enabled.")
            self.run_command([FAN, "status"], self.show_fan_status)

    def close(self) -> None:
        self.closing = True
        for job in (self.light_job, self.fan_job, self.renew_job, self.refresh_job):
            if job is not None:
                self.root.after_cancel(job)
        self.workers.shutdown(wait=True, cancel_futures=True)
        if not self.auto_enabled.get():
            try:
                subprocess.run([FAN, "auto"], capture_output=True, timeout=12, check=False)
            except (OSError, subprocess.TimeoutExpired):
                pass  # The root helper's independent timer is the backup.
        self.root.destroy()

    def run(self) -> None:
        self.root.mainloop()


if __name__ == "__main__":
    ControlCenter().run()
