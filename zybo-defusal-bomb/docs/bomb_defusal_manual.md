# ZynqBomb — Official Bomb Defusal Manual (Rev 2.0 — Standalone Zybo Z7-10)

> **FOR AUTHORIZED DEFUSAL EXPERTS ONLY**  
> **100% Standalone FPGA Hardware — No Screen Needed!**  
> One teammate operates the **Zybo Z7-10** ("Defuser"). The other reads **this manual** ("Expert").  
> Disarm all **4 Stages** before the 3:00 timer hits `00:00` or before reaching **3 Strikes**.

---

## General Controls & Status Indicators

* **Starting the Bomb:** In `IDLE` (`LD6` breathing cyan, `LD0–LD3` chasing), press **`BTN0`** to arm the bomb. A 50/125 MHz hardware LFSR generates a fresh random Serial Number and puzzle set every round.
* **Strikes & Timer Acceleration:**
  * **0 Strikes:** Normal countdown (`1.00×` speed)
  * **1 Strike:** Timer accelerates to **`1.25×`** speed (`LD6` briefly strobes red)
  * **2 Strikes:** Timer accelerates to **`1.50×`** speed
  * **3 Strikes:** **IMMEDIATE DETONATION** (`LD6` rapid red strobe, `LD0–LD3` alternating flash)
* **Time & Strike Peek (`Hold BTN2` during Stages 1, 2, or 4):**
  * **`LD0–LD3` Remaining Time Fuel Bar:** `4 LEDs` (> 2:15) | `3 LEDs` (1:30–2:15) | `2 LEDs` (0:45–1:30) | `1 LED` (0:20–0:45) | `Blinking LD0` (< 0:20!)
  * **`LD6` Strike Color:** **GREEN** = 0 strikes | **YELLOW** = 1 strike | **RED** = 2 strikes
* **Emergency Hardware Reset:** **Hold `BTN3` for 2 full seconds** at any time to return to `IDLE`.

---

## Stage 1: On the Subject of Wires (`SW0 – SW3` + Wire Scanner)

In Stage 1, the Zybo automatically scans through **5 inspection slots** every **1.2 seconds**.  
*(Tip: **Hold `BTN1`** at any time to freeze the scanner on the current slot!)*

| Scanner Display on `LD0–LD3` | RGB LED `LD6` Meaning |
| :---: | :--- |
| **`LD0` ON** (`0001`) | Color of **Wire 0 (`SW0`)** — RED / BLUE / YELLOW / WHITE |
| **`LD1` ON** (`0010`) | Color of **Wire 1 (`SW1`)** — RED / BLUE / YELLOW / WHITE |
| **`LD2` ON** (`0100`) | Color of **Wire 2 (`SW2`)** — RED / BLUE / YELLOW / WHITE |
| **`LD3` ON** (`1000`) | Color of **Wire 3 (`SW3`)** — RED / BLUE / YELLOW / WHITE |
| **4-bit Binary Serial** | **`LD6` = GREEN** → Check **`LD0`**: ON = **ODD** serial, OFF = **EVEN** serial! |

Read all 4 wire colors and serial parity, then flip **the FIRST switch below that applies**:

1. If there is **more than 1 RED wire** AND the **Serial Number is ODD (`LD0` ON during GREEN slot)**:  
   → **Flip the LAST RED wire** (highest-numbered switch `SW3 → SW0` that is RED).
2. Otherwise, if the **last wire (`SW3`) is YELLOW** AND there are **NO RED wires**:  
   → **Flip `SW0`**.
3. Otherwise, if there is **exactly 1 BLUE wire**:  
   → **Flip `SW0`**.
4. Otherwise, if there is **more than 1 YELLOW wire**:  
   → **Flip `SW3`**.
5. Otherwise:  
   → **Flip `SW1`**.

*Flipping the wrong switch triggers a **Strike** — re-check the scanner and flip the right switch!*

---

## Stage 2: On the Subject of The Button (`BTN0` + Live BCD LEDs + `LD6`)

In Stage 2, **`LD0–LD3`** display the countdown timer's live **seconds-ones digit (`9 → 0`) in 4-bit binary** (`LD3` = 8, `LD2` = 4, `LD1` = 2, `LD0` = 1).

1. **Press and HOLD `BTN0`** — **`LD6`** lights up in a secret color.
2. **RELEASE `BTN0`** at the exact moment `LD0–LD3` display the matching binary digit:

| RGB LED `LD6` Color (While Holding `BTN0`) | Target Digit | Release When `LD3 LD2 LD1 LD0` Shows... |
| :---: | :---: | :---: |
| **RED** | **`1`** | **`0 0 0 1`** (Only `LD0` ON) |
| **BLUE** | **`4`** | **`0 1 0 0`** (Only `LD2` ON) |
| **YELLOW** | **`5`** | **`0 1 0 1`** (`LD2` and `LD0` ON) |
| **WHITE** | **`0`** | **`0 0 0 0`** (All 4 LEDs OFF) |

*Releasing on the wrong digit triggers a **Strike** — simply press and hold `BTN0` again.*

---

## Stage 3: On the Subject of Simon Says (`LD0–LD3` & `BTN0–BTN3`)

`LD0–LD3` flash a growing sequence across **4 sub-stages** (1 → 2 → 3 → 4 flashes).  
Check **`LD6`** for your current Strike Count (**GREEN** = 0, **YELLOW** = 1, **RED** = 2) and press the **translated button**:

| Flashing LED | 0 Strikes (`LD6` GREEN) | 1 Strike (`LD6` YELLOW) | 2 Strikes (`LD6` RED) |
| :---: | :---: | :---: | :---: |
| **`LD0`** | **`BTN1`** | **`BTN3`** | **`BTN2`** |
| **`LD1`** | **`BTN0`** | **`BTN2`** | **`BTN3`** |
| **`LD2`** | **`BTN3`** | **`BTN1`** | **`BTN0`** |
| **`LD3`** | **`BTN2`** | **`BTN0`** | **`BTN1`** |

> **Tip:** Quick taps on `BTN3` count as Simon inputs; only holding `BTN3` for 2 full seconds triggers Global Reset.

---

## Stage 4: On the Subject of Morse Code (`LD3` + `LD6`, `SW0–SW3`, `BTN0`)

`LD0–LD2` glow solid green while **`LD3` and `LD6` (Yellow)** blink a repeating 3-letter secret word in **International Morse Code** read from FPGA Block RAM (short = dot `•`, long = dash `—`, long dark gap = end of word).

1. Decode the blinking word using the table below.
2. Dial the matching **4-bit switch code** on `SW3 SW2 SW1 SW0` (`SW3` = MSB, `SW0` = LSB).
3. Press **`BTN0`** to submit and **DEFUSE THE BOMB**!

| Word | International Morse Code | Switch Code (`SW3 SW2 SW1 SW0`) |
| :---: | :---: | :---: |
| **`SOS`** | `• • •   — — —   • • •` | **`0 0 1 1`** (`SW1, SW0` UP) |
| **`RED`** | `• — •   •   — • •` | **`0 1 0 1`** (`SW2, SW0` UP) |
| **`CUT`** | `— • — •   • • —   —` | **`0 1 1 0`** (`SW2, SW1` UP) |
| **`ARM`** | `• —   • — •   — —` | **`1 0 0 1`** (`SW3, SW0` UP) |
| **`BIT`** | `— • • •   • •   —` | **`1 0 1 0`** (`SW3, SW1` UP) |
| **`HEX`** | `• • • •   •   — • • —` | **`1 1 0 0`** (`SW3, SW2` UP) |
| **`RUN`** | `• — •   • • —   — •` | **`1 1 0 1`** (`SW3, SW2, SW0` UP) |
| **`END`** | `•   — •   — • •` | **`1 1 1 1`** (All 4 switches UP) |

---

## Post-Game: Black Box BRAM Event Log Replay (`DEFUSED` / `DETONATED`)

After a round ends (`LD6` solid **GREEN** for Defused or **RED Strobe** for Detonated):
* **Tap `BTN1`** repeatedly to step through every event saved in the **Simple Dual-Port BRAM** right on the board LEDs:
  * **`LD6` Event Color:** **CYAN** = Start | **GREEN** = Stage Solved | **YELLOW** = Strike | **WHITE** = Defused | **RED** = Detonated
  * **`LD2–LD0` Binary Stage Number:** `001` = Wires | `010` = Button | `011` = Simon | `100` = Morse
* **Tap `BTN2`** to return cleanly to `IDLE` for a new round.
