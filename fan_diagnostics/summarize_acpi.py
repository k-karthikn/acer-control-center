#!/usr/bin/env python3
"""Extract relevant fan branches from this laptop's disassembled DSDT."""

import re
import sys
from pathlib import Path


def branch(lines: list[str], code: str) -> tuple[int, list[str]] | None:
    pattern = re.compile(rf"If \(\(ToInteger \(Arg1\) == 0x{code}\)\)")
    for start, line in enumerate(lines):
        if not pattern.search(line):
            continue
        result = [line]
        depth = 0
        opened = False
        for current in lines[start + 1 :]:
            result.append(current)
            depth += current.count("{") - current.count("}")
            opened |= "{" in current
            if opened and depth == 0:
                break
        return start + 1, result
    return None


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("Usage: summarize_acpi.py DSDT.dsl fan-methods.md")
    source, destination = map(Path, sys.argv[1:])
    lines = source.read_text(errors="replace").splitlines()
    sections = [
        "# Fan-related ACPI methods — Acer Aspire Lite AL15-52",
        "",
        "Generated from this machine's DSDT. Line numbers refer to `DSDT.dsl`.",
        "This is firmware code, not proof that every command has a working fan behind it.",
        "No fan-setting method is called by this analysis.",
        "",
        "The WMI entry point is `\\_SB_.WMI_.WMBB`. Its `GCMD` handler contains",
        "the fan-info branches below. `SCMD` contains potential fan setters, shown",
        "for analysis only.",
        "",
    ]
    names = {
        "63": "Fan info 1 — read",
        "64": "Fan info 2 — read",
        "6E": "Fan info 3 — read",
        "68": "Fan speed value — set, not tested",
        "69": "Automatic fan mode — set, not tested",
    }
    for code, name in names.items():
        found = branch(lines, code)
        sections.append(f"## 0x{code}: {name}")
        sections.append("")
        if found is None:
            sections.append("No branch found in this DSDT.")
        else:
            line_number, body = found
            sections.append(f"DSDT line {line_number}:")
            sections.append("")
            sections.append("```asl")
            sections.extend(body)
            sections.append("```")
        sections.append("")

    sections.extend(
        [
            "## Other fan-related fields",
            "",
            "The DSDT also defines fan flags, `FANQ`, and fan curve fields.",
            "These names alone do not establish an RPM value or a safe control range.",
            "",
            "```text",
        ]
    )
    field_names = re.compile(r"\b(?:FAN[01Q]|F[123][TDR][1234])\s*,")
    for number, line in enumerate(lines, start=1):
        if field_names.search(line):
            sections.append(f"{number}: {line.strip()}")
    sections.extend(["```", ""])
    destination.write_text("\n".join(sections))


if __name__ == "__main__":
    main()
