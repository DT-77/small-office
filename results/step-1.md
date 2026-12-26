# Step 1 test

Run on 26 December 2026, 11:57 with `scripts\4-Test-Office.ps1`. **All 18 answers are right.**

| From | LX01 | DC01 | PC01 | Names | Internet | Home |
|---|---|---|---|---|---|---|
| LX01 | yes | yes | yes | yes | yes | yes |
| DC01 | yes | yes | yes | yes | yes | no |
| PC01 | yes | yes | yes | yes | yes | no |

- **Names:** the names of the three machines lead to the right addresses.
- **Internet:** a web page opens.
- **Home:** the laptop's side of LX01. Only LX01 may reach it. For DC01 and PC01, "no" is the right answer.

| Machine | Address | System | Trial left |
|---|---|---|---|
| LX01 | 10.84.20.1 | Ubuntu 26.04.1 LTS | no limit |
| DC01 | 10.84.20.10 | Microsoft Windows Server 2025 Standard Evaluation | 179 days |
| PC01 | 10.84.20.101 | Microsoft Windows 11 Enterprise Evaluation | 89 days |
