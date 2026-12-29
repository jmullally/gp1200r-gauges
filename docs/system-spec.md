# GP1200R Replacement Dash: System Specification

Draft 1, 2026-12-29. Input for the SysML v2 model. The names in section 5 are a contract: copy them exactly.

**What exists today:** a display mockup running on a 2.8" CYD with simulated data, dash firmware whose logic is tested on a PC, and ski simulator firmware. Neither the dash firmware nor the simulator has run on hardware. The interface board, final display, housing and simulator hardware are all **planned**, not built. Nothing has been connected to a ski.

**Source codes used below**

| Code | Source |
|---|---|
| SCH-A to SCH-G | `docs/interface-schematic.html`, sheets A to G |
| SCH-J1, SCH-BOM, SCH-BRING, SCH-BENCH, SCH-SPRING | Same page: J1 table, parts list, bring-up order, bench test plan, spring checks |
| RM | `README.md` |
| MOCK | `firmware/dash_mockup/dash_mockup.ino` |
| SIM | `firmware/ski_simulator/ski_simulator.ino` |
| MAN p.x | Yamaha service manual LIT-18616-02-15, page x (copyrighted; facts restated only) |
| OWN | Owner decision |
| DER | Derived here by analysis (section 7) |
| PROP | Proposed here. Not in any source; needs owner agreement (section 9) |

**Read first:** schematic Rev B corrected four faults found while writing this spec: OI-1 (oil levels reversed), OI-2 (a steady tach voltage kept the dash on), OI-3 (R7 under-rated) and OI-5 (J2 too small). The corrections are calculated, not yet tested on hardware. VB-11 and VB-21 test the first two.

---

## 1. Purpose, scope and context

**Purpose.** Replace the dead multifunction meter of a 2001 Yamaha GP1200R with a digital dash that shows speed, rpm, fuel, oil, warnings and engine hours, turns on with the ski, and does not drain the battery when off.

**In scope (the system, `dash`).** Interface board, Qualia ESP32-S3 with round display, GPS, IMU, two buttons, added water-temperature probe, housing, adapter harness and dash firmware.

**Out of scope.** The ski's electrical system and engine; saltwater use (OWN: fresh water only); a custom PCB (OWN); matching the original meter's look or mounting (OWN).

### Stakeholders

| ID | Stakeholder | Concerns |
|---|---|---|
| `owner` | Owner (also builder and rider) | Works automatically, no battery drain, buildable with common parts, bench-testable over winter |
| `rider` | Rider on the water | Readable in sunlight, trustworthy warnings |
| `builder` | Builder and tester | Perfboard, multimeter and 3D printer; no oscilloscope or logic analyzer needed |

### Context

| External element | Relationship to the dash |
|---|---|
| Ski battery, 12 V 19 Ah (MAN p.2-1, 2-5) | Constant 12 V through the ski's 10 A fuse |
| CDI unit | Tach pulses; three warning lines pulled to ground when active |
| Start switch | 12 V while the start button is held (lanyard attached) |
| Paddle-wheel sensor | Powered by the dash; returns 2 pulses per turn |
| Fuel sender, oil level sensor | Variable resistance to ground |
| Stock buzzer | Sounded by the dash |
| Rider | Reads the display, hears the buzzer, presses two buttons |
| GPS satellites | Position and speed signals |
| Phone or laptop | Receives GPX ride files (transfer method undecided, TBD-9) |
| Ski simulator | Enabling test system. Replaces the ski at J1 on the bench. Never part of the installed system |

---

## 2. Operating modes

State machine `DashModes`. Alerts run in a parallel region, `AlertStates`, because they overlay the running screen.

### 2.1 States

| State | What is true | Source |
|---|---|---|
| `off` | Q1 off, 5 V absent, leakage only (< 20 µA) | SCH-A |
| `waking` | WAKE holds Q2 on, Q1 on, Qualia booting. Firmware must raise HOLD within about 1 s | SCH-A |
| `running` | HOLD high, tach pulses present. Full gauges, warnings active | SCH-A, C |
| `afterRideSummary` | HOLD high, engine stopped after a ride. Ride summary shown, CDI warnings ignored | SCH-C, SCH-BENCH |
| `buttonWake` | HOLD high, engine not started. Shows fuel, hours or last ride | SCH-E |
| `shuttingDown` | Totals saved, HOLD driven low, waiting for 5 V to fall | SCH-A; save step PROP |

### 2.2 Transitions

| ID | From | To | Trigger | Timing |
|---|---|---|---|---|
| T1 | `off` | `waking` | Start wire goes to 12 V | 5 V within 0.5 s (SCH-BENCH) |
| T2 | `off` | `waking` | BTN1 pressed | 5 V within 0.5 s (SCH-BENCH) |
| T3 | `off` | `waking` | Tach pulses drive WAKE | Slower than T1, because each pulse adds only a little charge (AN-9) |
| T4 | `waking` | `running` | HOLD high and engine started | HOLD within about 1 s |
| T5 | `waking` | `buttonWake` | HOLD high and engine not started | HOLD within about 1 s |
| T6 | `waking` | `off` | HOLD never raised | About 7 s after the wake input is released (6.2 to 7.9 s expected, see AN-1) |
| T7 | `buttonWake` | `running` | Engine started | |
| T8 | `buttonWake` | `shuttingDown` | Timeout | Not specified in any source: TBD-3 |
| T9 | `running` | `afterRideSummary` | Tach pulses absent (lanyard pulled, stall) | Detection time TBD-4 |
| T10 | `afterRideSummary` | `running` | Tach pulses return | |
| T11 | `afterRideSummary` | `shuttingDown` | Summary time elapsed | About 60 s after engine stop (SCH-BENCH) |
| T12 | `afterRideSummary`, `buttonWake` | `shuttingDown` | Low battery with engine stopped | Threshold TBD-5 |
| T13 | `shuttingDown` | `off` | HOLD low and WAKE discharged | Immediate if WAKE is already discharged, otherwise up to the wake hold time |
| T14 | `shuttingDown` | `waking` | A wake input goes active before 5 V falls | Behavior is an assumption, A-5 |
| T15 | any powered state | `off` | Supply removed | Immediate. Totals must survive (DAT-1) |
| T16 | `running`, `afterRideSummary`, `buttonWake`, `shuttingDown` | `off`, or `waking` if WAKE is still charged | Firmware hangs and the watchdog drops HOLD (PROP) | Within 30 s (PWR-15). With tach pulses present the dash stays powered and restarts |

*Engine started* means tach pulses are present and either rpm is above a stored threshold set between cranking and idle speed (TBD-17), or pulses have lasted more than 10 s (P). The threshold keeps cranking from counting as a ride. The 10 s covers a wrong pulses-per-rev setting, which could make idle read below the threshold. So a start press that only cranks the engine stays in `buttonWake` (assumption A-4).

### 2.3 Alert region `AlertStates`

| State | Entry condition (only with tach pulses present for CDI lines) | Behavior |
|---|---|---|
| `noAlert` | No active condition | Buzzer off. The firmware does not run in `off`, so no alert can sound there |
| `intermittentWarning` | Overheat 1, exhaust temperature, low oil, or low fuel | Icon and intermittent beep |
| `overheatAlert` | Overheat 2 | Full-screen alert and steady tone. Takes priority over `intermittentWarning` |

The beep on/off times are not in the sources (TBD-6).

---

## 3. Use cases

| ID | Name | Actor | Summary |
|---|---|---|---|
| UC-1 | `RideTheSki` | rider | Press start; the dash wakes, shows live gauges, then shows a summary and turns itself off after the engine stops |
| UC-2 | `RespondToWarning` | rider | A warning sounds and shows; the rider backs off or stops |
| UC-3 | `CheckStatusEngineOff` | rider | Press BTN1 with the engine off to see fuel, hours or the last ride |
| UC-4 | `ResetTrip` | rider | Press BTN2 to reset the trip |
| UC-5 | `ExportRide` | rider | Get a GPX file of a ride onto a phone or laptop |
| UC-6 | `CalibrateDash` | builder | Set tach pulses per rev and fuel end points; let the paddle factor learn from GPS |
| UC-7 | `BenchTestDash` | builder | Plug the ski simulator into J1 and run scenarios |
| UC-8 | `InstallDash` | builder | Check the ski harness with a multimeter, then plug in the adapter harness |

---

## 4. Requirements

Priority: M = must, S = should, C = could. Method: T = test, D = demonstration, I = inspection, A = analysis. Phase: B = bench, K = on the ski. Values marked (P) are proposed, not sourced.

### 4.1 Power (PWR)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| PWR-1 | StartWake | The dash shall bring its 5 V rail up within 0.5 s of the start wire (J1-3) going to 12 V. | Turns on automatically with the ski | OWN, SCH-BENCH | M | T | B, K |
| PWR-2 | ButtonWake | The dash shall bring its 5 V rail up within 0.5 s of BTN1 being pressed with the engine off. | Check fuel, hours or last ride without starting | SCH-E, SCH-BENCH | M | T | B |
| PWR-3 | FirmwareHold | The firmware shall drive HOLD high within 1 s of the 5 V rail coming up. | Takes over before WAKE decays | SCH-A | M | T | B |
| PWR-4 | MinimumWakeHold | The wake latch shall keep the 5 V rail on for at least 2 s (P) after a wake input of at least 11.5 V, applied for at least 0.1 s (P), is released with HOLD low. | Longer than the 1.5 s that firmware may need. Design target is about 7 s | SCH-A, DER AN-1 | M | T, A | B |
| PWR-5 | EngineKeepsPower | The dash shall stay powered while tach pulses are present, regardless of the state of HOLD. | A firmware fault must not blank the dash underway | SCH-A | M | T | B |
| PWR-6 | AfterRideShutoff | The dash shall switch off its 5 V rail 60 s ±10 s (tolerance P) after the engine stops. | Shows the summary, then stops drawing current | SCH-BENCH | M | T | B, K |
| PWR-7 | OffStateCurrent | The dash shall draw less than 20 µA from a 12.6 V supply when off. | No parasitic drain | OWN, SCH-A, SCH-BENCH | M | T | B, K |
| PWR-8 | ShutoffAnyTachLevel | The dash shall switch off as in PWR-6 with the tach line resting at any steady voltage from 0 V to 14.4 V (P). | The resting level of G is unknown. The stock display turns itself off after 30 s with G held at 12 V (MAN p.7-36, 7-37), so a high level at rest is plausible. C7 blocks steady voltage (AN-9) | OWN, DER AN-9 | M | T | B, K |
| PWR-9 | SupplyRange | The dash shall operate normally with a supply of 11.5 V to 16 V. | Resting battery to over-charge | SCH-BENCH | M | T | B |
| PWR-10 | CrankingDip | The dash shall survive a supply dip to 7 V lasting 2 s, either without resetting or by recovering with no loss of stored data. | Engine cranking | SCH-A, SCH-BENCH | M | T, A | B |
| PWR-11 | ReversePolarity | The dash shall draw no more than 1 mA (P) from a reversed 12 V supply and work normally once it is corrected. | Miswired battery. Source says "draws nothing"; see OI-7 | SCH-A, SCH-BENCH | M | T | B |
| PWR-12 | SurgeClamp | The dash shall have a transient suppressor (D2, P6KE20A) across its protected 12 V rail. | Harness voltage spikes | SCH-A | S | I | B |
| PWR-13 | InputFusing | The dash shall be supplied through a 2 A fuse (F1). | Limits fault current | SCH-A | M | I | B |
| PWR-14 | LowBatteryShutoff | The dash shall shut down early when the engine is stopped and battery voltage is below a stored threshold (TBD-5). | Leaves enough charge to start | SCH-D | S | T | B |
| PWR-15 | HangRelease | The dash shall release HOLD within 30 s (P) of the firmware ceasing to run normally. | A hung firmware would hold the latch and drain the battery | OWN, PROP | S | T | B |
| PWR-16 | ButtonWakeShutoff | When woken by BTN1 with the engine not started, the dash shall switch off its 5 V rail after a stored timeout (TBD-3). | A press with the engine off must not leave the dash on | OWN, PROP | M | T | B |

### 4.2 Sensing (SNS)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| SNS-1 | TachAccuracy | The dash shall measure engine speed within 1 % of the simulator setting, from 1,350 rpm to 9,000 rpm. | Full range with margin. Lower bound is the manual's idle spec | SCH-BENCH, MAN p.3-8 | M | T | B |
| SNS-2 | TachAmplitude | The dash shall count tach pulses with peak amplitudes from 5 V to 40 V. | The G waveform is unknown | SCH-B, SCH-SPRING | M | T, A | B, K |
| SNS-3 | TachPulsesPerRev | The dash shall use a stored, adjustable value for tach pulses per crankshaft revolution. | Unknown until measured (TBD-1) | SCH-B, RM | M | D | B, K |
| SNS-4 | PaddleSpeed | The dash shall measure paddle-wheel speed within 1 mph (P) of the simulator setting at 5, 20, 50 and 70 mph. | Source says "matches the simulator" | OWN, SCH-BENCH | M | T | B |
| SNS-5 | PaddleSupply | The dash shall supply the paddle sensor with 10 V ±5 % (tolerance P) at any battery voltage from 12 V to 16 V (P). | Close to the stock meter's 10.5 V | SCH-B, MAN p.7-40 | M | T | B |
| SNS-6 | PaddleAutoCal | The dash shall learn the paddle speed factor from GPS during straight, steady runs. | No manual calibration run | SCH-B, SCH-SPRING | S | D | K |
| SNS-7 | GpsSpeed | The dash shall measure speed over ground from GPS within 2 mph (P) of a reference at steady speed. | GPS is the chosen speed source | OWN, SCH-BENCH | M | T | B, K |
| SNS-8 | FuelLevel | The dash shall convert fuel sender resistance from 0 Ω to 803 Ω into a fuel level within 10 % of full (P) of a straight line between stored empty and full points. | Matches the stock sender. 0 Ω is full, see AN-3 | SCH-D, MAN p.7-34, 7-36 | M | T | B, K |
| SNS-9 | FuelSmoothing | The dash shall smooth the fuel reading so that the displayed level does not follow wave motion. | Slosh. Time constant TBD-7 | SCH-D | S | T, D | B, K |
| SNS-10 | OilLevelDecode | The dash shall decode the oil sensor as full at 0 to 3 Ω, mid at about 100 Ω and low at about 300 Ω. | Follows the manual | MAN p.7-33, 7-37 | M | T | B, K |
| SNS-11 | OilSensorOpenIsLow | The dash shall treat an open oil sensor circuit as low oil. | Fail-safe, and how the stock meter behaves | MAN p.7-37 | M | T | B |
| SNS-12 | BatteryVoltage | The dash shall measure battery voltage within 0.1 V of a multimeter at 11.5, 12.6 and 14.4 V. | Needs calibration, see AN-4 | SCH-BENCH | M | T | B |
| SNS-13 | WaterTemperature | The dash shall measure cooling-water temperature within 3 °F in ice water and in boiling water (about 211 °F). | Added sensor, not on the stock ski | SCH-D, SCH-BENCH | S | T | B |
| SNS-14 | WarningLineSensing | The dash shall detect each of the three CDI warning lines being pulled to ground. | Overheat 1, overheat 2, exhaust | SCH-C, MAN p.7-38, 7-39 | M | T | B, K |
| SNS-15 | OptoIsolation | The dash shall couple the tach, paddle, warning, start and BTN1 signals to the 3.3 V logic only through optocouplers. | Keeps harness spikes away from the ESP32. Does not cover analog inputs, OI-6 | SCH-B, C | M | I | B |

### 4.3 Alarms (ALM)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| ALM-1 | Overheat2Alert | The dash shall show a full-screen alert and sound a steady tone while tach pulses are present and overheat 2 is active. | Most serious CDI warning; steady tone as stock | SCH-C, MAN p.7-39 | M | T | B, K |
| ALM-2 | Overheat1Warning | The dash shall show an icon and sound the intermittent pattern while tach pulses are present and overheat 1 is active, unless overheat 2 is active (ALM-1 then applies). | As stock | SCH-C, MAN p.7-38 | M | T | B, K |
| ALM-3 | ExhaustWarning | The dash shall show an icon and sound the intermittent pattern while tach pulses are present and the exhaust temperature warning is active, unless overheat 2 is active (ALM-1 then applies). | As stock | SCH-C, MAN p.7-39 | M | T | B, K |
| ALM-4 | LowOilWarning | The dash shall show an icon and sound the intermittent pattern when the oil level is low, unless overheat 2 is active (ALM-1 then applies). | Oil-injected two-stroke | SCH-D, MAN p.7-37 | M | T | B |
| ALM-5 | LowFuelWarning | The dash shall show an icon and sound the intermittent pattern when fuel is below a stored threshold (TBD-8), unless overheat 2 is active (ALM-1 then applies). | The stock meter does this; the design does not mention it | MAN p.7-36 | S | T | B |
| ALM-6 | WarningGating | The dash shall ignore the CDI warning lines while no tach pulses are present. | An unpowered CDI may let them sit low | SCH-C, SCH-BENCH | M | T | B |
| ALM-7 | BuzzerDrive | The dash shall sink up to 150 mA from the stock buzzer. | The buzzer check limit | SCH-SPRING, SCH-E | M | T, A | B, K |

### 4.4 Display (DSP)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| DSP-1 | SunlightReadability | The display shall let the rider read speed and rpm at arm's length, outdoors at noon at full backlight, through the housing window. | Top technical risk: a 2.1-inch screen means small digits, and its backlight is fixed at 25 mA | OWN, SCH-BENCH | M | D | B |
| DSP-2 | SpeedReadout | The dash shall show GPS speed in mph as the main number. | Primary use | OWN, MOCK | M | D | B |
| DSP-3 | NoLockIndication | The dash shall show "--" instead of a speed while GPS has no lock. | Never show a wrong number | MOCK | M | D | B |
| DSP-4 | PerimeterTach | The dash shall show engine speed as an arc around the edge of the round display. | Owner liked it | OWN, MOCK | S | D | B |
| DSP-5 | TachColorZones | The dash shall change the tach color at stored amber and red thresholds (TBD-2). | Warns near the limit | MOCK, RM | S | D | B |
| DSP-6 | FuelReadout | The dash shall show the fuel level. | Stock function | RM, MOCK | M | D | B |
| DSP-7 | OilReadout | The dash shall show the oil state. | Stock function | RM, MOCK | M | D | B |
| DSP-8 | BatteryReadout | The dash shall show battery voltage. | | SCH-D, MOCK | S | D | B |
| DSP-9 | WaterTempReadout | The dash shall show water temperature in °F. | | SCH-D, MOCK | S | D | B |
| DSP-10 | EngineHoursReadout | The dash shall show engine hours to 0.1 h. | Stock function | RM, MOCK | M | D | B |
| DSP-11 | TripAndTopSpeed | The dash shall show trip distance and top speed. | | MOCK | S | D | B |
| DSP-12 | RideSummary | The dash shall show a ride summary from engine stop until it turns off. | | SCH-BENCH | S | D | B |
| DSP-13 | ButtonWakeScreen | When woken by BTN1 with the engine off, the dash shall show fuel, engine hours and the last ride's summary. | Check the ski without starting it | SCH-E | S | D | B |
| DSP-14 | ScreenChange | The dash shall change screens when the rider presses BTN1 while it is on. | BTN1 is also the mode button | SCH-E | S | D | B |

### 4.5 Data and extras (DAT)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| DAT-1 | PersistTotals | The dash shall retain engine hours, odometer and trip through a supply cut at any moment, losing no more than the last 60 s (P) of accumulation. | The latch or battery can cut power mid-ride | SCH-BENCH | M | T | B |
| DAT-2 | TripReset | The dash shall reset the trip when the rider operates BTN2. | | SCH-E | S | D | B |
| DAT-6 | KeepLastRide | The dash shall keep the last ride's summary while it is off. | DSP-13 needs it | SCH-E, DER | S | D | B |
| DAT-3 | GpxExport | The dash shall provide each ride as a GPX file that the rider can download to a phone or laptop. | Most-wanted extra | OWN, SCH-BENCH | C | D | B |
| DAT-4 | LeanAngle | The dash shall show lean angle from the IMU. | Most-wanted extra. Accuracy TBD-10 | OWN, SCH-BENCH | C | D | B |
| DAT-5 | GForce | The dash shall show g-force from the IMU. | Most-wanted extra. Accuracy TBD-10 | OWN, SCH-BENCH | C | D | B |

### 4.6 Environment (ENV)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| ENV-1 | SprayResistance | The housing shall admit no water during a garden-hose spray. | Watercraft use. Duration not specified, TBD-11 | SCH-BENCH | M | T | B |
| ENV-2 | NoFogging | The display window shall not fog when moved from 30 min in a freezer into a warm room. | Condensation | SCH-BENCH | M | T | B |
| ENV-3 | HeatInSun | The display shall stay readable after 1 h in direct sun. | Dark housing in summer | SCH-BENCH | M | T | B |
| ENV-4 | IgnitionNoise | The dash shall show no false rpm readings, false warnings or resets caused by ignition noise at high rpm. | Real ignition noise cannot be simulated on the bench | SCH-SPRING | M | T | K |

### 4.7 Constraints (CON)

| ID | Name | Statement | Rationale | Source | Pri | Method | Phase |
|---|---|---|---|---|---|---|---|
| CON-1 | StockConnectors | The dash shall connect to the ski only through the original meter connectors, leaving the ski's harness uncut. | Reversible | RM, SCH-J1 | M | I, D | B, K |
| CON-2 | PerfboardBuild | The interface board shall be built on perfboard with through-hole parts and ready-made modules. | No custom PCB; common parts | OWN, SCH-BOM | M | I | B |
| CON-3 | BenchTestable | The simulator, bench supply, a test load and direct-wired sensors shall exercise every J1 signal without the ski. | Ski in storage until spring 2027 | OWN, SCH-G | M | D | B |
| CON-4 | SimpleTestEquipment | Each verification shall need no oscilloscope or logic analyzer. | Owner has a multimeter | OWN | S | I | B |
| CON-5 | DisplayModule | The dash shall use the Adafruit Qualia ESP32-S3 (#5800) with the 2.1" round 480x480 display (#5806). | Chosen hardware | OWN, RM | M | I | B |

**Total: 67** (46 must, 18 should, 3 could).

---

## 5. Architecture and naming contract

### 5.1 Conventions

- Part, port, attribute and action usages are `lowerCamelCase`. Definitions are `UpperCamelCase`.
- Requirement definitions use the Name column of section 4, with the ID as the short name, for example `requirement def <'PWR-1'> StartWake`.
- Verification names (section 8), calculation names (section 7) and state names (section 2) are also part of the contract.
- **Port directions are written from the dash's side.** The ski, rider and simulator use the conjugated port (`~`).
- Reference designators go in a `refDes` attribute. R1 and U1 exist twice: on the interface board (sheet A) and in the simulator (sheet G).
- ADC channels are called `ain0` to `ain3` here, because the Qualia also has pins named A0 and A1.
- Avoid `start` and `done` as names; SysML actions already have features with those names.

### 5.2 Packages

| Package | Contents |
|---|---|
| `GP1200RDash` | Top-level package |
| `DashItems` | Item definitions (5.7) |
| `DashInterfaces` | Port and interface definitions (5.6, 5.8) |
| `DashParts` | Dash part definitions (5.4) |
| `DashContext` | Ski, rider, simulator and context (5.3, 5.5) |
| `DashBehavior` | States, use cases, software functions |
| `DashRequirements` | Section 4 |
| `DashAnalysis` | Section 7 |
| `DashVerification` | Section 8 |

### 5.3 Context parts

| Usage | Definition | Owner | Notes |
|---|---|---|---|
| `operationalContext` | `OperationalContext` | (top) | Installed on the ski |
| `benchContext` | `BenchContext` | (top) | Bench testing |
| `dash` | `ReplacementDash` | both contexts | The system of interest |
| `ski` | `Ski` | `operationalContext` | |
| `rider` | `Rider` | both contexts | |
| `gpsSatellites` | `GpsConstellation` | both contexts | |
| `phoneLaptop` | `PhoneLaptop` | both contexts | |
| `skiSimulator` | `SkiSimulator` | `benchContext` | Enabling system |
| `benchSupply` | `BenchSupply` | `benchContext` | 0 to 30 V, current limited |
| `battery` | `SkiBattery` | `ski` | 12 V, 19 Ah |
| `meterFuse` | `SkiMeterFuse` | `ski` | 10 A |
| `cdiUnit` | `CdiUnit` | `ski` | |
| `startSwitch` | `StartSwitch` | `ski` | |
| `lanyardSwitch` | `LanyardSwitch` | `ski` | Must be attached for the start wire to go live |
| `paddleSensor` | `PaddleSensor` | `ski` | 2 pulses per turn |
| `fuelSender` | `FuelSender` | `ski` | Switched resistor ladder (MAN p.7-32), so it changes in steps |
| `oilLevelSensor` | `OilLevelSensor` | `ski` | Three levels |
| `stockBuzzer` | `StockBuzzer` | `ski` | |

### 5.4 Dash parts

| Usage | Definition | Ref | Type | Owner | Function |
|---|---|---|---|---|---|
| `adapterHarness` | `AdapterHarness` | | New matching connectors (6.6) to J1 | `dash` | Joins ski connectors, grounds and buzzer + |
| `interfaceBoard` | `InterfaceBoard` | | Perfboard, about 70 x 90 mm | `dash` | Switches power and conditions signals |
| `qualia` | `QualiaBoard` | | Adafruit #5800 | `dash` | Runs firmware, drives display |
| `roundDisplay` | `RoundDisplay` | | Adafruit #5806, 2.1", 480x480, no touch. Active area 53.3 mm across | `dash` | Shows information |
| `gpsReceiver` | `GpsReceiver` | | u-blox NEO-M9N | `dash` | Speed, position |
| `imu` | `ImuModule` | | LSM6DSOX | `dash` | Lean, g-force |
| `modeButton` | `ModeButton` | BTN1 | 16 mm IP67, switches 12 V | `dash` | Mode, wake |
| `tripButton` | `TripButton` | BTN2 | 16 mm IP67, 3.3 V | `dash` | Reset, trip |
| `waterTempProbe` | `WaterTempProbe` | | 10k NTC, B 3950 | `dash` | Cooling outlet temperature |
| `housing` | `DashHousing` | | Design not started | `dash` | Weather protection |
| `displayWindow` | `DisplayWindow` | | Design not started | `housing` | Clear cover |
| `dashFirmware` | `DashFirmware` | | `firmware/dash`, not yet run on hardware | `qualia` | Performs the functions in 5.9 |
| `powerSection` | `PowerSection` | sheet A | | `interfaceBoard` | Protection, latch, 5 V |
| `inputFuse` | `InputFuse` | F1 | 2 A blade | `powerSection` | Fault protection |
| `reverseDiode` | `SchottkyDiode` | D1 | 1N5822 | `powerSection` | Blocks reverse polarity |
| `surgeClamp` | `TransientSuppressor` | D2 | P6KE20A | `powerSection` | Clamps 12 V spikes |
| `bulkCapacitor` | `Capacitor` | C1 | 100 µF 35 V | `powerSection` | Smooths V12P |
| `gateClamp` | `ZenerDiode` | D3 | 1N4744A, 15 V | `powerSection` | Protects Q1 gate |
| `powerSwitch` | `PChannelMosfet` | Q1 | IRF9Z34N | `powerSection` | Switches V12P to V12SW |
| `wakeSwitch` | `NChannelMosfet` | Q2 | 2N7000 | `powerSection` | Turns Q1 on from WAKE |
| `holdSwitch` | `NpnTransistor` | Q3 | 2N3904 | `powerSection` | Turns Q1 on from HOLD |
| `wakeCapacitor` | `Capacitor` | C2 | 4.7 µF 25 V | `powerSection` | Stores wake charge |
| `wakeBleed` | `Resistor` | R3 | 1 MΩ | `powerSection` | Sets wake hold time |
| `wakeClamp` | `ZenerDiode` | D5 | 1N4742A, 12 V | `powerSection` | Caps WAKE |
| `tachWake` | `TachWakeInput` | C7, D9 | 0.1 µF 100 V film or X7R; 1N4148 | `powerSection` | Lets tach pulses, but not a steady level, charge WAKE |
| `regulator5V` | `StepDownRegulator` | U1 | Pololu D36V28F5, 5 V 3.2 A | `powerSection` | Powers the Qualia |
| `pulseSection` | `PulseInputSection` | sheet B | | `interfaceBoard` | Tach and paddle inputs |
| `tachResistor` | `Resistor` | R7 | 2.2 kΩ 1 W | `pulseSection` | Limits tach LED current |
| `tachOpto` | `Optocoupler` | U2 | PC817 | `pulseSection` | Isolates tach |
| `paddleOpto` | `Optocoupler` | U3 | PC817 | `pulseSection` | Isolates paddle |
| `sensorSupply` | `LinearRegulator` | U4 | 78L10, 10 V | `pulseSection` | Powers the paddle sensor |
| `pulseShaper` | `SchmittInverter` | U5 | 74HC14 | `pulseSection` | Sharpens both pulse trains |
| `switchSection` | `SwitchInputSection` | sheet C | | `interfaceBoard` | Warning and switch inputs |
| `oh1Opto`, `oh2Opto`, `exhOpto` | `Optocoupler` | (none) | PC817, Type L | `switchSection` | Isolate the warning lines |
| `startOpto`, `modeButtonOpto` | `Optocoupler` | (none) | PC817, Type H | `switchSection` | Isolate start and BTN1 |
| `ioExpander` | `IoExpander` | U7 | MCP23008 | `switchSection` | Digital inputs to I2C |
| `analogSection` | `AnalogInputSection` | sheet D | | `interfaceBoard` | Fuel, oil, battery, temperature |
| `adc` | `AnalogConverter` | U6 | ADS1115, Adafruit #1085 | `analogSection` | Digitizes `ain0` to `ain3` |
| `batteryDivider` | `VoltageDivider` | (none) | 47k / 10k 1 % | `analogSection` | Scales V12SW by 5.7 |
| `fuelPullup`, `oilPullup` | `Resistor` | (none) | 1 kΩ 1 % to 3V3 | `analogSection` | Turn resistance into voltage |
| `tempPullup` | `Resistor` | (none) | 10 kΩ 1 % to 3V3 | `analogSection` | Turns resistance into voltage |
| `buzzerSection` | `BuzzerSection` | sheet E | | `interfaceBoard` | Buzzer driver |
| `buzzerSwitch` | `NpnTransistor` | Q4 | PN2222A | `buzzerSection` | Switches buzzer − to ground |
| `buzzerFlyback` | `SignalDiode` | D8 | 1N4148 | `buzzerSection` | Absorbs coil spike |

### 5.5 Simulator parts (owner `skiSimulator`)

| Usage | Definition | Ref | Function |
|---|---|---|---|
| `simController` | `SimController` | | ESP32 DevKitC running `simFirmware` |
| `simFirmware` | `SimFirmware` | | Scenarios `ride`, `alarms`, `sweep`, `stall`. Owned by `simController` |
| `simDriver` | `DarlingtonArray` | U1 (sheet G) | ULN2003A, pulls lines to ground |
| `startRelay` | `StartRelay` | K1 | Puts 12 V on Ch |
| `manualStartButton` | `PushButton` | SW1 | Manual start |
| `fuelPot` | `FuelPot` | VR1 | 1 kΩ, stands in for the fuel sender |
| `oilSelector` | `OilSelector` | SW2 | 0 Ω full, 100 Ω mid or 300 Ω low |
| `tachLevelJumper` | `TachLevelJumper` | JP1 | Tach pull-up to 12 V or 5 V |
| `simBuzzer` | `SimBuzzer` | BZ1 | Stands in for the stock buzzer |

### 5.6 Port definitions

| Port definition | Usage on `dash` | Items (direction from the dash) | Pins |
|---|---|---|---|
| `SkiPowerPort` | `skiPower` | in `batteryPower : ElectricPower` | J1-1, J1-2 |
| `StartSensePort` | `startSense` | in `startSignal : SwitchedVoltage` | J1-3 |
| `TachPort` | `tachInput` | in `tachPulses : PulseSignal` | J1-4 |
| `WarningPort` | `warningInput` | in `oh1Signal`, `oh2Signal`, `exhSignal : WarningSignal` | J1-5, 6, 7 |
| `PaddlePort` | `paddleInput` | out `paddleSupply : ElectricPower`; in `paddlePulses : PulseSignal` | J1-8, 9 |
| `FuelPort` | `fuelInput` | in `fuelResistance : ResistanceSignal` | J1-10 |
| `OilPort` | `oilInput` | in `oilResistance : ResistanceSignal` | J1-11 |
| `BuzzerPort` | `buzzerOutput` | out `buzzerDrive : SwitchedVoltage` | J1-12 |
| `ButtonPort` | `riderButtons` | in `modePress`, `tripPress : ButtonPress` | J2 |
| `RiderDisplayPort` | `riderDisplay` | out `displayedInfo : DisplayedInfo` | |
| `GnssPort` | `gnssInput` | in `gnssSignal : GnssSignal` | |
| `RideDataPort` | `rideData` | out `gpxFile : GpxFile` | Transport TBD-9 |

Internal port definitions:

| Port definition | Between | Items (from the first-named side) |
|---|---|---|
| `Power5VPort` | `powerSection` → `qualia` | out `supply5V : ElectricPower` |
| `HoldPort` | `qualia` → `powerSection` | out `holdCommand : LogicSignal` |
| `LogicPulsePort` | `pulseSection` → `qualia` | out `tachLogic`, `paddleLogic : PulseSignal` |
| `BuzzerCommandPort` | `qualia` → `buzzerSection` | out `buzzerCommand : LogicSignal` |
| `I2cPort` | `qualia` ↔ `adc`, `ioExpander`, `gpsReceiver`, `imu` | inout `i2cData : I2cData`; out `supply3V3 : ElectricPower` |
| `SwitchedPowerPort` | `powerSection` → `pulseSection`, `switchSection`, `analogSection` | out `supply12VSwitched : ElectricPower` (V12SW) |
| `DisplayDataPort` | `qualia` → `roundDisplay` | out `pixelData : PixelData` |
| `ProbePort` | `waterTempProbe` → `analogSection` | out `probeResistance : ResistanceSignal` (J3) |

### 5.7 Item definitions

| Item | Attributes | Used for |
|---|---|---|
| `ElectricPower` | `voltage`, `current` | Battery, V12P, V12SW, 10 V, 5 V, 3V3 |
| `SwitchedVoltage` | `voltage`, `isActive` | Start wire, buzzer low side |
| `PulseSignal` | `frequency`, `amplitude` | Tach, paddle |
| `WarningSignal` | `isPulledLow` | Overheat 1, overheat 2, exhaust |
| `ResistanceSignal` | `resistance` | Fuel, oil, water probe |
| `LogicSignal` | `isHigh` | HOLD, buzzer command |
| `I2cData` | `address` | Sensor bus |
| `PixelData` | (none) | Qualia to display |
| `GnssSignal` | (none) | Satellites to receiver |
| `ButtonPress` | (none) | Rider to buttons |
| `DisplayedInfo` | (none) | Display to rider |
| `WarningSound` | `isSteady` | `stockBuzzer` to rider |
| `GpxFile` | (none) | Dash to phone or laptop |
| `RideTotals` | `engineHours`, `odometer`, `trip`, last ride's time, distance and top speed | Stored totals (software) |
| `SensorReadings` | `rpm`, `gpsSpeed`, `paddleSpeed`, `fuelLevel`, `oilLevel`, `batteryVoltage`, `waterTemperature`, `leanAngle`, `gForce`, `hasGpsLock` | Data shared between software functions |

Enumerations: `OilLevelKind` {`full`, `mid`, `low`}; `BeepPatternKind` {`silent`, `intermittent`, `steady`}.

### 5.8 Interface definitions and connections

| Interface definition | Usage | Ends |
|---|---|---|
| `PowerInterface` | `batteryLink` | `ski.battery` via `ski.meterFuse` to `dash.skiPower` |
| `StartInterface` | `startLink` | `ski.startSwitch` to `dash.startSense` |
| `TachInterface` | `tachLink` | `ski.cdiUnit` to `dash.tachInput` |
| `WarningInterface` | `warningLink` | `ski.cdiUnit` to `dash.warningInput` |
| `PaddleInterface` | `paddleLink` | `ski.paddleSensor` to `dash.paddleInput` |
| `FuelInterface` | `fuelLink` | `ski.fuelSender` to `dash.fuelInput` |
| `OilInterface` | `oilLink` | `ski.oilLevelSensor` to `dash.oilInput` |
| `BuzzerInterface` | `buzzerLink` | `dash.buzzerOutput` to `ski.stockBuzzer` |
| `GnssInterface` | `gnssLink` | `gpsSatellites` to `dash.gnssInput` |
| `RiderInterface` | `riderDisplayLink`, `riderButtonLink` | `dash.riderDisplay`, `dash.riderButtons` to `rider` |
| `RideDataInterface` | `rideDataLink` | `dash.rideData` to `phoneLaptop` |

In `benchContext`, `skiSimulator` offers the same ski-side ports, so the same interface definitions apply. Power comes from `benchSupply`.

**Additions made while modeling.** The model needed a few names beyond the tables above:

- `SkiPowerPort` also carries `groundReturn`, and the buzzer's + lead has its own terminal, `buzzerPlus`.
- `SoundPort` and `SoundInterface` carry `WarningSound` from the buzzer to the rider.
- `RiderInterface` is split into `RiderDisplayInterface` and `RiderButtonInterface`.
- Supporting resistors, diodes and capacitors from the schematic, including R1 and R2, are in `DashParts`.
- `MeterConnector` describes the stock connectors in 6.6.
- `Terminal` is one electrical terminal, and `PressPort` is the face of one button.
- The paddle, fuel, oil, probe, 5 V and I2C ports also carry `groundReturn`, and J3 is `ProbeConnector`.
- Links inside the dash have their own definitions: `Power5VInterface`, `HoldInterface`, `LogicPulseInterface`, `BuzzerCommandInterface`, `I2cInterface`, `SwitchedPowerInterface`, `DisplayDataInterface` and `ProbeInterface`.
- `TachWakeInput` couples the tach to WAKE through C7 and D9. The start and BTN1 inputs use the plain `WakeInput`.
- `benchContext` links the simulator to the dash's boundary ports, as on the ski. Physically it plugs straight into J1, and the adapter harness is not fitted.

### 5.9 Software functions (performed by `dashFirmware`)

Written in `firmware/dash`, not yet run on hardware. Usage name on the left, action definition on the right.

| Usage | Definition | Function | Satisfies (with hardware) |
|---|---|---|---|
| `managePower` | `ManagePower` | Raises and drops HOLD, runs `DashModes` | PWR-3, 6, 14, 16 |
| `superviseFirmware` | `SuperviseFirmware` | Watchdog that releases HOLD after a hang (PROP) | PWR-15 |
| `measureEngineSpeed` | `MeasureEngineSpeed` | Counts tach pulses, detects engine stopped | SNS-1, 3 |
| `measurePaddleSpeed` | `MeasurePaddleSpeed` | Counts paddle pulses, applies the learned factor | SNS-4 |
| `learnPaddleFactor` | `LearnPaddleFactor` | Compares paddle with GPS on steady runs | SNS-6 |
| `readGps` | `ReadGps` | Speed, position, lock state | SNS-7 |
| `readAnalogInputs` | `ReadAnalogInputs` | Fuel, oil, battery, water temperature | SNS-8 to 13 |
| `readSwitchInputs` | `ReadSwitchInputs` | Warning lines, start, buttons | SNS-14 |
| `readImu` | `ReadImu` | Lean and g-force, mount tilt correction | DAT-4, 5 |
| `evaluateAlarms` | `EvaluateAlarms` | Gates and prioritizes warnings, runs `AlertStates` | ALM-1 to 6 |
| `driveBuzzer` | `DriveBuzzer` | Produces the beep pattern | ALM-1 to 5 |
| `renderDisplay` | `RenderDisplay` | Draws gauges, alerts and summary | DSP-2 to 14 |
| `accumulateTotals` | `AccumulateTotals` | Hours, odometer, trip, top speed | DSP-10, 11 |
| `persistTotals` | `PersistTotalsToFlash` | Saves and restores totals | DAT-1, 6 |
| `handleButtons` | `HandleButtons` | Mode change, trip reset | DAT-2, DSP-14 |
| `logRide` | `LogRide` | Records the track | DAT-3 |
| `exportGpx` | `ExportGpx` | Provides the file | DAT-3 |

---

## 6. Interface tables

### 6.1 J1, Deutsch DT 12-pin

| Pin | Net | Ski wire (meter side) | Carries |
|---|---|---|---|
| 1 | +12V | R, 6-pin natural; buzzer L/R joined here | Constant battery, through the ski's 10 A fuse |
| 2 | GND | B, 6-pin natural; B from speed, fuel and oil joined here | Single star ground |
| 3 | CH | Ch, single-pin | 12 V while start is held |
| 4 | TACH | G, 6-pin natural | Tach pulses from CDI |
| 5 | OH1 | Gy/B, 6-pin natural | Overheat 1, pulled low when active |
| 6 | OH2 | Gy/R, 6-pin natural | Overheat 2, pulled low when active |
| 7 | EXH | Gy/Y, 6-pin natural | Exhaust temperature, pulled low when active |
| 8 | SPD+ | R/W, white 3-pin | 10 V out to paddle sensor |
| 9 | SPD | Y, white 3-pin | Square wave, 2 pulses per turn |
| 10 | FUEL | W/L, green 2-pin | Fuel sender, 0 to 800 Ω to ground |
| 11 | OIL | L, white 2-pin | Oil sensor, 0 Ω full, 100 Ω mid or 300 Ω low, to ground |
| 12 | BUZ− | L/B, buzzer lead | Buzzer low side, switched by Q4 |

Colors change across some connectors (MAN p.7-32). On the ski's side the 6-pin supply wire is R/W, not R; the paddle sensor's own leads are R/Y, Y and B/Y; the buzzer's are R and B.

J2 carries the two buttons (V12P and BTN1 signal; BTN2 signal and GND). J2 is a 4-pin connector: 1 V12P, 2 BTN1, 3 BTN2, 4 GND. J3 carries the two probe wires.

### 6.2 Qualia pins

| Pin | Net | Direction | Use |
|---|---|---|---|
| A0 | TACH | in | Each pulse is timed by interrupt |
| A1 | PADDLE | in | Each pulse is timed by interrupt. Leave the backlight-PWM jumper open |
| SCK | HOLD | out | High keeps power on |
| MOSI | BUZZER | out | High sounds the buzzer |
| TX | LOG | out | GPIO43. One line of readings a second for bench tests. In Arduino code use the number, because the core's `TX` name is A1 on this board |
| MISO, CS | spare | | MISO may take the MCP23008 INT line |
| STEMMA QT | I2C, 3V3 | in/out | Bus, and 3.3 V supply for the perfboard logic |
| 5V, GND | +5V | in | From U1 through a power-only USB-C pigtail |

Leave the +25, +50 and +100 backlight jumpers open: this display's limit is the default 25 mA (Adafruit Qualia guide, Backlight Settings).

### 6.3 I2C map

| Device | Address | Part |
|---|---|---|
| MCP23008 | 0x20 | `ioExpander` |
| PCA9554A | 0x3F | On the Qualia; used by the display |
| NEO-M9N | 0x42 | `gpsReceiver` |
| ADS1115 | 0x48 | `adc` |
| LSM6DSOX | 0x6A | `imu` |

No address conflicts. The Qualia supplies the pull-ups; add no others.

### 6.4 ADC channels (`adc`, ±4.096 V range)

| Channel | Source | Network | Expected voltage |
|---|---|---|---|
| `ain0` | Fuel sender | 1k to 3V3 | 0 V (full) to 1.47 V (empty) |
| `ain1` | Oil sensor | 1k to 3V3 | 0 V full, 0.30 V mid, 0.76 V low; 3.3 V open |
| `ain2` | V12SW | 47k / 10k | V12SW ÷ 5.7 |
| `ain3` | Water probe | 10k to 3V3 | 1.65 V at 25 °C, 0.37 V at 80 °C |

Each channel has 1 kΩ in series and 100 nF to ground. The full/low meanings follow the manual.

### 6.5 Expander channels (`ioExpander`, active low)

| Channel | Signal |
|---|---|
| GP0 | OH1 (Gy/B) |
| GP1 | OH2 (Gy/R) |
| GP2 | EXH (Gy/Y) |
| GP3 | START (Ch) |
| GP4 | BTN1 |
| GP5 | BTN2 |
| GP6, GP7 | Spare, internal pull-ups on |

### 6.6 Stock meter connectors

Sumitomo MT .090 (2.3 mm) sealed. Identified by comparing photos of the stock meter's harness with supplier photos and the manual's wire colors, not from markings on the housings. The adapter harness needs the meter-side half.

| Usage in `adapterHarness` | Housing | Wires (meter side) | Meter-side half | Ski-side half |
|---|---|---|---|---|
| `mainConnector` | Natural, 6-way | R, B, G, Gy/B, Gy/R, Gy/Y | 6180-6181, socket | 6189-6171 |
| `startConnector` | White, 1-way | Ch | 6187-1171, pin | 6180-1181 |
| `paddleConnector` | White, 3-way | R/W, Y, B | 6180-3241, socket | 6187-3231 |
| `fuelConnector` | Green, 2-way | W/L, B | Socket. 6180-2593 proposed, **not confirmed** | 6187-2583 proposed, **not confirmed** |
| `oilConnector` | White, 2-way | L, B | 6180-2321, socket | 6187-2311 |
| `buzzerConnector` | Black, 2-way | L/R, L/B | 6180-2322, socket | 6187-2311 in black |

Terminals are 1500-0110 (socket) and 1500-0105 (pin), with wire seal 7160-8234; the green connector's depend on confirming it. Its proposed part matches in color and ways, but its openings look different from the photo. Cavity positions are not known (TBD-16).

---

## 7. Analyses

All values were recomputed for this spec. Component figures marked † are general datasheet values, not in the project sources; check them against the parts bought. Assumed drops: silicon diode 0.6 V, opto LED 1.2 V, D1 0.4 V.

| ID | Calculation name | Agrees with source? |
|---|---|---|
| AN-1 | `WakeHoldTime` | Yes, "about 7 s" is within range |
| AN-2 | `PulseFrequency` | Not stated in source |
| AN-3 | `PullupVoltage` | Yes, since Rev B |
| AN-4 | `BatterySense` | Divider yes; **diode drop omitted (OI-4)** |
| AN-5 | `ThermistorVoltage` | Yes |
| AN-6 | `TachResistorPower` | Yes, since Rev B |
| AN-7 | `OffStateDrain` | Consistent |
| AN-8 | `GateVoltage` | Yes |
| AN-9 | `TachLineRestLevel` | Yes, since Rev B. Weak tach signals are marginal (OI-19) |
| AN-10 | `BuzzerBaseDrive` | Marginal at 150 mA (OI-8) |
| AN-11 | `SoakCycleMargin` | Yes |

**AN-1 WakeHoldTime.** `t = R3 * C2 * ln(V0 / Vth)`, with `V0 = (12 V − 0.6 V) * R3 / (R3 + 10 kΩ) = 11.29 V`, R3 = 1 MΩ, C2 = 4.7 µF (time constant 4.7 s). The 2N7000 threshold is 0.8 to 3.0 V, typically 2.1 V†.

| Vth | Hold time |
|---|---|
| 3.0 V | 6.2 s |
| 2.55 V | 7.0 s (the source value) |
| 2.1 V | 7.9 s |
| 0.8 V | 12.4 s |

Worst case with C2 20 % low, Vth 3.0 V and 5 µA zener leakage†: 2.7 s at 12 V and 2.6 s at 11.5 V. Firmware needs up to 1.5 s from the press (0.5 s for 5 V plus the 1 s HOLD deadline), so the margin is about 1 s.

The press must also be long enough to charge C2. A 0.1 s press at 11.5 V still gives 2.4 s in the worst case, and a 0.05 s press gives 1.8 s. If the start wire sags to 7 V when released, the worst case is 1.3 s, less than the 1.5 s needed. Tach pulses add only a little charge while cranking, so do not count on them here. The firmware should raise HOLD as the first step of its startup, well before the 1 s deadline.

**AN-2 PulseFrequency.** `f = rpm * pulsesPerRev / 60`.

| Pulses per rev | 1,350 rpm | 8,000 rpm | 9,000 rpm |
|---|---|---|---|
| 1 | 22.5 Hz | 133 Hz | 150 Hz |
| 2 | 45 Hz | 267 Hz | 300 Hz |
| 3 (simulator default) | 67.5 Hz | 400 Hz | 450 Hz |
| 6 | 135 Hz | 800 Hz | 900 Hz |

Paddle on the simulator: 2 Hz per mph (placeholder), so 140 Hz at 70 mph. The simulator rounds its output to whole hertz. At 1,350 rpm and 3 pulses per rev that is up to 0.7 % error, most of the 1 % budget. Turn its ±0.8 % jitter off for SNS-1. It also ignores changes smaller than 0.5 Hz, so return to 0 rpm before each set point near idle.

**AN-3 PullupVoltage.** `V = 3.3 V * R / (1000 Ω + R)`.

| Input | R | V |
|---|---|---|
| Fuel, full | 0 to 8 Ω | 0 to 0.026 V |
| Fuel, middle of the pot | 400 Ω | 0.943 V |
| Fuel, empty | 757 / 780 / 803 Ω | 1.42 / 1.45 / 1.47 V |
| Oil, full | 0 to 3 Ω | 0 to 0.010 V |
| Oil, mid | 97 to 103 Ω | 0.292 to 0.308 V |
| Oil, low | 292 to 308 Ω | 0.746 to 0.777 V |

*Fuel direction:* the schematic says the manual does not state which end is full. It can be worked out. The meter check on p.7-36 reads full with the sender input shorted and warns of low fuel with it open. The drawing on p.7-34 agrees: about 780 Ω with the float at the far end from the mounting flange. So **0 Ω is full and about 780 Ω is empty**. Confirm on the ski (VS-7).

*Oil direction:* p.7-33 shows about 300 Ω with both floats at the bottom and about 0 Ω with both raised. The p.7-37 check warns of low oil when the input is open. So **0 Ω is full and 300 Ω is low**. Schematic Rev A had these reversed.

**AN-4 BatterySense.** `Vain2 = V12SW / 5.7`, where `V12SW = Vbattery − V(D1) − V(Q1)`.

| Battery | Source method (no drop) | With 0.4 V drop |
|---|---|---|
| 11.5 V | 2.018 V | 1.947 V |
| 12.6 V | 2.211 V | 2.140 V |
| 14.4 V | 2.526 V | 2.456 V |

Two 1 % resistors alone allow about ±0.21 V error at 12.6 V, and the uncorrected diode drop adds about 0.4 V. SNS-12's 0.1 V needs an offset and gain calibration.

**AN-5 ThermistorVoltage.** `R = 10000 * exp(3950 * (1/T − 1/298.15))` with T in kelvin; `V = 3.3 * R / (R + 10000)`.

| Temperature | R | V |
|---|---|---|
| 0 °C (32 °F) | 33.6 kΩ | 2.54 V |
| 25 °C | 10.0 kΩ | 1.65 V |
| 80 °C | 1.27 kΩ | 0.37 V |
| 99.5 °C (211 °F) | 707 Ω | 0.22 V |

**AN-6 TachResistorPower.** `I = (V − 1.2) / R7`; `P = I² * R7`, for a steady level or an AC square wave (D6 conducts on the other half).

| Tach level | Current | Power |
|---|---|---|
| 5 V | 1.7 mA | 0.007 W |
| 12 V | 4.9 mA | 0.053 W |
| 34.4 V | 15.1 mA | 0.50 W |
| 40 V | 17.6 mA | 0.68 W |
| 48.1 V | 21.3 mA | 1.00 W (the rating) |

A 0 to 40 V pulse at 50 % duty averages 0.34 W, and a steady 40 V, or ±40 V AC, gives 0.68 W. Both are within the 1 W rating.

*Weak-signal case:* on the simulator's 5 V setting, R1 (1 kΩ) is in series, so LED current is only `(5 − 1.2) / 3200 = 1.2 mA`. The output needs `(3.3 − 0.2) / 4700 = 0.66 mA`, a transfer ratio of at least 56 %. The PC817 guarantees 50 % at 5 mA† and less at low current, so this case is marginal (OI-9).

**AN-7 OffStateDrain.** `Ah = I * hours`. At the 20 µA limit: 0.088 Ah over six months (4,380 h), or 0.46 % of the 19 Ah battery. Full discharge would take about 108 years, far slower than self-discharge. The limit itself is ample. This does not show that the design meets it: C1 (100 µF, 35 V) alone may leak up to about 35 µA by the usual datasheet limit†, though aged-in parts normally leak far less (OI-18). Only VB-1 can show it.

**AN-8 GateVoltage.** `Vgs = −(Vbattery − 0.4) * R1 / (R1 + R2)` with R1 = 100 kΩ, R2 = 10 kΩ. At 12.6 V: −11.1 V. At 16 V: −14.2 V, inside the 15 V clamp. At the 7 V test dip: −6.0 V. The source's −7 V cranking figure matches a battery at 8.1 V. All exceed the 4 V maximum threshold. At the 7 V dip U1 sees about 6.6 V against its stated limit of about 6 V, a margin of 0.6 V.

**AN-9 TachLineRestLevel.** The tach reaches WAKE through 10 kΩ, C7 (0.1 µF) and a diode, with D9 from C7 to ground. C7 blocks steady voltage, so only two things matter.

*A single jump to a steady level* adds `(Vrest − 0.6) * C7 / (C7 + C2)` to WAKE, which then drains through R3. Q2 needs at least 0.8 V†.

| Jump from 0 V to | Nominal parts | C7 10 % high, C2 20 % low |
|---|---|---|
| 14.4 V | 0.29 V | 0.39 V |
| 40 V | 0.82 V | 1.12 V |

So no level up to 14.4 V wakes the dash or keeps it on. A jump to 40 V could switch it on for a second or two at most.

*Pulses* hold WAKE near `(Vswing − 1.2) * f * C7 * R3 / (1 + f * C7 * R3)`. Q2 needs 3.0 V at worst and 2.1 V typically†. The ULN2003A pulls the line down to about 0.9 V†. All rows are at idle, 1,350 rpm.

| Signal | Swing | WAKE |
|---|---|---|
| Simulator at 12 V, 3 pulses per rev | 7.7 V | 5.7 V |
| Simulator at 12 V, 1 pulse per rev | 7.7 V | 4.5 V |
| 5.1 V peak (VB-7), 3 pulses per rev | 4.2 V | 2.6 V |
| Simulator at 5 V, 3 pulses per rev | 2.9 V | 1.5 V |

A 12 V signal holds the latch with margin. A 5 V signal holds it with a typical Q2 but not a worst-case one (OI-19). The simulator's 5 V setting does not, because R7 loads it down to 3.8 V. In normal use the firmware holds the power on through HOLD, so this path is only a backup.

The real CDI's resting level is still unknown, but it no longer matters below 14.4 V.

**AN-10 BuzzerBaseDrive.** Base current is `(3.3 − 0.7) / 1000 = 2.6 mA`. At 150 mA the transistor needs a gain of 58. A common rule for full saturation is a gain of 10. Expect a higher voltage drop at full current; it may still be adequate.

**AN-11 SoakCycleMargin.** In `ride`, rpm reaches 0 at 75.1 s and the scenario ends at 76 s. The next start is at 166 s, and the dash should be off by about 135 s, or 145 s at the slow end of PWR-6. Margin is about 31 s, and at least 20 s. WAKE has long since discharged by then, so it adds no time.

---

## 8. Verification plan

VB = bench, VS = spring, on the ski. Items marked (P) are proposed additions; the rest come from the source test plan. Measure off-state current in series with J1-1 only, so that simulator loads are not counted.

### 8.1 Bench

| ID | Name | Procedure and pass condition | Verifies |
|---|---|---|---|
| VB-1 | `VerifyOffCurrent` | Dash off, 12.6 V supply, multimeter on µA. Pass: under 20 µA. Repeat with the simulator's tach line resting high (`tachrest 1`) | PWR-7 |
| VB-2 | `VerifyWake` | Simulator `start`, then BTN1, each from off. Pass: 5 V within 0.5 s; Qualia boots and raises HOLD within 1 s of 5 V coming up. Leave it after BTN1: it turns off at the stored timeout. Then crank for under 10 s without starting: no ride summary appears. A phone's slow-motion video can time it (P). | PWR-1, PWR-2, PWR-3, PWR-16 |
| VB-3 | `VerifyAfterRide` | `run ride`. Pass: summary shown, off 50 to 70 s after lanyard off, back under 20 µA. Then press BTN1: fuel, hours and the last ride are shown. | PWR-6, PWR-7, DSP-12, DSP-13, DAT-6 |
| VB-4 | `VerifyCrankingDip` | Hold start, drop the supply to 7 V for 2 s. Pass: no reset, or clean recovery with nothing lost | PWR-10 |
| VB-5 | `VerifySupplyRange` | 16 V for a few minutes, and 11.5 V (P). Pass: works normally, nothing warm | PWR-9 |
| VB-6 | `VerifyReversePolarity` | Unplug the simulator, which would conduct in reverse, and any USB cable. Connect only J1-1 and J1-2, reverse the leads, 100 mA limit. Repeat with the stock buzzer: + to J1-1, − to J1-12. Pass: 1 mA (P) or less both times, then works when corrected | PWR-11 |
| VB-7 | `VerifyTachSweep` | Jitter off. With JP1 at 12 V, set `rpm` 1350, 3000, 6000 and 9000, returning to 0 before each. Then `run sweep`. For the 5 V limit, keep JP1 at 12 V and change the simulator's R1 to 3.9 kΩ, so J1-4 peaks at about 5.1 V. Check that peak on the multimeter with the simulator stopped and `tachrest 1` (P). Pass: within 1 % at each point, no dropouts in the sweep at either level | SNS-1, SNS-2 |
| VB-8 | `VerifyPaddleSweep` | `mph` 5, 20, 50, 70. Measure J1-8 with a 1 kΩ load to ground, at 12 V and 16 V supply (P). Pass: matches within 1 mph; 9.5 to 10.5 V | SNS-4, SNS-5 |
| VB-9 | `VerifyWarnings` | Set oil and fuel to normal levels. `run alarms`, then each warning with the engine off. Pass: correct icon and beep pattern, steady tone whenever overheat 2 is on; ignored at 0 rpm | SNS-14, ALM-1, ALM-2, ALM-3, ALM-6 |
| VB-10 | `VerifyFuelInput` | VR1 at 0, 400 and 780 Ω. Pass: 0 Ω reads full, 780 Ω empty, 400 Ω about half; end points stored; low-fuel icon and beeps below the stored threshold. Then turn VR1 back and forth about once a second: the reading stays steady | SNS-8, SNS-9, ALM-5, DSP-6 |
| VB-11 | `VerifyOilInput` | SW2 through all positions, then disconnect it (P). Pass: 0 Ω full, 100 Ω mid, 300 Ω low, open low; low raises the warning | SNS-10, SNS-11, ALM-4, DSP-7 |
| VB-12 | `VerifyBatteryReading` | 11.5, 12.6 and 14.4 V. Pass: within 0.1 V of the multimeter | SNS-12, DSP-8 |
| VB-13 | `VerifyWaterTemp` | Probe in ice water, then boiling water. Pass: 32 °F and about 211 °F, within 3 °F | SNS-13, DSP-9 |
| VB-14 | `VerifyPersistence` | Hold steady `rpm` and `mph` for at least 10 min. Log the totals in seconds from the spare TX pin through a USB-serial adapter, connecting only TX and GND, because a USB cable to the Qualia would keep it powered. Cut power several times at random moments, including during a save. Pass: totals survive, with no more than the last 60 s lost. If the odometer and trip use only GPS speed (TBD-13), they are tested in VB-15 | DAT-1 |
| VB-15 | `VerifyInCar` | Drive with the dash on a fused 12 V outlet, simulator supplying rpm. Pass: speed within 2 mph of a phone's GPS at steady speed, GPX downloads and opens, lean and g-force look right. Unplug the power once while moving: the odometer and trip lose no more than the last 60 s | SNS-7, DSP-2, DAT-1, DAT-3, DAT-4, DAT-5 |
| VB-16 | `VerifySoak` | `loop 1`, `run ride`, overnight. Pass: every cycle wakes and shuts down; no hangs or resets. | PWR-6 |
| VB-17 | `VerifySunlight` | Outdoors at noon, full backlight, through the actual window. Pass: speed and rpm readable at arm's length | DSP-1 |
| VB-18 | `VerifyHousing` | Hose spray; 30 min freezer then warm room; 1 h in the sun. Pass: no water, no fogging, still readable | ENV-1, ENV-2, ENV-3 |
| VB-19 | `VerifyWakeHold` | Sheet A only: hold Ch at 12 V for about half a second, then release. Pass: 5 V stays on at least 2 s, then goes off. Expect 6 to 13 s | PWR-4 |
| VB-20 | `VerifyHoldRelease` | Test sketch raises, then drops HOLD. Pass: stays on until HOLD drops | Confirms the HOLD circuit before the real firmware exists. VB-2 times HOLD |
| VB-21 (P) | `VerifyTachLevelShutoff` | After the engine stops, unplug the simulator's TACH wire, then hold J1-4 at 0, 5, 12 and 14.4 V DC through a 100 Ω resistor. Take 5 V from the DevKit, and raise the supply for 14.4 V. Pass: still turns off on time. Then, from off, apply each level again: the dash stays off | PWR-8 |
| VB-22 (P) | `VerifyFirmwareFaults` | Use firmware test commands, never a jumper on the HOLD pin. With tach pulses at 1,350 rpm and JP1 at 12 V, command HOLD low: stays on. Repeat at 5 V, with R1 as in VB-7, and record the result (OI-19). With no pulses, stop the main loop: HOLD released within 30 s and the dash turns off. | PWR-5, PWR-15 |
| VB-23 (P) | `VerifyTachHighAmplitude` | Power the dash and simulator from a separate 12 V battery or adapter; never put 30 V on J1-1, because D2 conducts from about 20 V. Move the simulator's ULN2003A pin 9 (COM) and the top of R1 from 12 V to the bench supply, use a 1 W R1, set `tachrest 1` so that R1 stays cool when stopped, and unplug the start relay. Join the two negatives. At 30 V, J1-4 peaks at about 21 V. Pass: counts correctly, R7 not overheated. AN-6 covers the rest up to 40 V | SNS-2 |
| VB-24 (P) | `VerifyBuzzerLoad` | Resistive load drawing 150 mA in place of the buzzer. Pass: Q4 not hot; record its voltage drop | ALM-7 |
| VB-25 (P) | `VerifyScreenContent` | Walk through every screen with BTN1, GPS disconnected and connected; operate BTN2; change pulses per rev and check the reading follows | SNS-3, DSP-2, DSP-3, DSP-4, DSP-5, DSP-10, DSP-11, DSP-14, DAT-2 |
| VB-26 (P) | `InspectBuild` | Inspect against the schematic and parts list | PWR-12, PWR-13, SNS-15, CON-1, CON-2, CON-4, CON-5 |
| VB-27 (P) | `VerifyLowBatteryShutoff` | Engine stopped, lower the supply below the threshold. Pass: shuts down early. | PWR-14 |
| VB-28 (P) | `VerifySimulatorCoverage` | Check that every J1 signal can be driven or loaded on the bench. J1-8 uses the VB-8 load, since the simulator does not connect to it | CON-3 |

### 8.2 Spring, on the ski

VS-1 to VS-5 measure the ski's own signals before the dash is connected. They confirm the inputs that the design assumes, but verify no requirement. VS-10 tests the installed dash.

| ID | Name | Procedure | Verifies |
|---|---|---|---|
| VS-1 | `CheckConstantPower` | Supply wire to B on the ski's 6-pin connector, ski off: about 12.5 V | Confirms assumption A-1 |
| VS-2 | `CheckStartWire` | Ch to B while pressing start, lanyard attached: about 12 V pressed, 0 V released. This cranks the engine | Confirms the start-wire input |
| VS-3 | `CheckTachWire` | G to B at idle: record DC, AC and Hz. For cranking, film the meter or use its MIN/MAX function, since the engine fires quickly | Confirms the tach input |
| VS-4 | `CheckSenders` | Fuel and oil resistance to B, with tank levels noted | Confirms the fuel and oil inputs |
| VS-5 | `CheckStockBuzzer` | 12 V across it, current in series: sounds, under 150 mA | Confirms the buzzer load |
| VS-6 | `CalibrateTach` | Set pulses per rev so that the ski reads 1,350 ±50 rpm at trolling speed, warm and in the water (MAN p.3-8) | SNS-3 |
| VS-7 | `CalibrateFuel` | Confirm which end is full, store the end points, watch for slosh | SNS-8, SNS-9 |
| VS-8 | `CheckCdiLines` | Adapted from the manual's checks (MAN p.7-38, 7-39), which are done without the engine. Engine running, dash connected: first measure each Gy wire to B, about 12 V expected. Then connect each to B through a 470 Ω, ½ W resistor, never directly, in case the CDI drives the line. Pass: overheat 1 and exhaust show an icon with intermittent beeps; overheat 2 shows the full-screen alert with a steady tone, through the stock buzzer | SNS-14, ALM-1, ALM-2, ALM-3, ALM-7 |
| VS-9 | `LearnPaddle` | Straight, steady runs. Pass: paddle factor converges to GPS, and GPS speed is within 2 mph of a phone's GPS | SNS-6, SNS-7 |
| VS-10 | `VerifyFirstRide` | First ride. Pass: wakes on the start button, connectors fit, rpm steady at high speed with no false warnings or resets, oil reading matches the tank, off 50 to 70 s after the engine stops | ENV-4, CON-1, PWR-1, PWR-6, PWR-8, SNS-2, SNS-10 |
| VS-11 (P) | `CheckEngineOffLevels` | **Do before connecting the dash.** Engine off, measure G and the three Gy lines to B. After installing, repeat the off-current check | PWR-7, PWR-8 |

---

## 9. Assumptions, open items and TBDs

### 9.1 Open items: contradictions and design concerns

| ID | Severity | Item | Suggested action |
|---|---|---|---|
| OI-1 | Closed | Schematic Rev A had the oil levels reversed: it called 300 Ω full and 0 Ω low. The manual (p.7-33 drawing, p.7-37 check) shows 0 Ω full and 300 Ω low | Corrected in Rev B on sheets D and G and in the bench plan. VS-4 confirms it on the ski |
| OI-2 | Closed | In schematic Rev A, any steady voltage on the tach line held WAKE on, so the dash might never have turned off | Corrected in Rev B: C7 and D9 pass only pulses (AN-9). The simulator now rests low, or high with `tachrest 1`. VB-21 proves it on the bench and VS-11 on the ski |
| OI-3 | Closed | In schematic Rev A, R7 was a ½ W part but could dissipate 0.68 W at a steady 40 V | Corrected in Rev B: R7 is a 1 W part |
| OI-4 | Medium | Battery sensing taps V12SW, after D1 and Q1, so it reads about 0.4 V low. The source formula omits this | Calibrate in firmware |
| OI-5 | Closed | In schematic Rev A, J2 was a 2-pin connector, but two buttons need four conductors | Corrected in Rev B: J2 is a 4-pin connector |
| OI-6 | Medium | The source says optocouplers keep harness spikes from reaching the ESP32. Fuel, oil and battery sensing bypass them, and ground is shared. Fuel and oil also tie to 3V3 through 1 kΩ | Accept, or add clamp diodes on the two sender inputs |
| OI-7 | Medium | The buzzer path does not pass through F1 or D1. With reversed leads, current can flow through the ESP32's MOSI pin, the 1 kΩ base resistor and Q4 into the buzzer. That could reach about 10 mA, ten times the PWR-11 limit, if the buzzer conducts in reverse | Measure in VB-6 with the buzzer connected |
| OI-8 | Low | Q4 base drive is marginal at 150 mA (AN-10) | Measure in VB-24 |
| OI-9 | Medium | Tach on the simulator's 5 V setting is marginal for the PC817 (AN-6) | If VB-7 drops out, lower R7 to 1 kΩ. Its 1 W rating then limits a steady tach level to about 33 V, so check VS-3 first |
| OI-10 | Low | The 78L10 needs roughly 2 V of headroom†, so SPD+ sags below 10 V when the battery is under about 12.4 V | SNS-5 now applies from 12 V up, where about 9.6 V remains. Below that, accept; the engine charges the battery when running |
| OI-11 | Low | The mockup tach ends at 8,000 rpm but tests run to 9,000 | Decide the scale |
| OI-12 | Closed | The schematic builds the adapter from the dead meter's pigtails, but also says to keep those pigtails as a fallback | Resolved: the owner is building a new harness with matching connectors (6.6), so the pigtails stay whole |
| OI-13 | Low | The USB-C port is used for power, which may block USB programming while installed | Decide the update method once the board is in hand |
| OI-14 | Low | The fuel sender changes in steps (MAN p.7-32), so the mockup's 1 % fuel readout shows more precision than exists | Show coarser steps |
| OI-15 | Low | The bench supply stops at 30 V, so 40 V tach tolerance cannot be fully tested | Rely on AN-6 |
| OI-16 | Low | README says "no power when off". The design draws leakage, under 20 µA | Treat under 20 µA as meeting the need (AN-7) |
| OI-17 | Medium | The proposed 11.5 V low-battery cutoff (TBD-5) equals the bottom of the normal supply range (PWR-9), and cranking dips well below it (PWR-10). The dash could shut off when it should not | Owner to choose a cutoff clear of 11.5 V, or narrow PWR-9 to engine running. Make the delay longer than cranking, and ignore the cutoff while start is pressed |
| OI-18 | Low | C1 is always connected and may leak more than the 20 µA allowed when off (AN-7) | Buy a low-leakage part, let it settle for a few minutes, and measure in VB-1 |
| OI-19 | Low | A weak tach signal may not keep the dash on by itself. With 5 V pulses at idle, WAKE reaches about 2.6 V, but Q2 may need up to 3.0 V (AN-9). It matters only if the firmware has also dropped HOLD | Record the 5 V result in VB-22. If the ski's signal is weak (VS-3), raise C7 to 0.22 µF or pick a Q2 with a lower threshold |

### 9.2 To be determined

| ID | Item | Current placeholder | Resolved by |
|---|---|---|---|
| TBD-1 | Tach pulses per rev, and G waveform and amplitude | 3 (simulator) | VS-3, VS-6 |
| TBD-2 | Amber and red tach marks | 6,000 and 7,000 rpm (mockup). The manual rates maximum output at 7,000 rpm (p.2-1), so this red mark would show at normal full throttle | Owner |
| TBD-3 | Button-wake timeout | None; 60 s proposed | Owner |
| TBD-4 | How long without tach pulses means engine stopped | 2 s, setting `stopMs` | Firmware design; confirm in VS-3 |
| TBD-5 | Low-battery shutoff voltage | None; 11.5 V proposed, with a delay. See OI-17 | Owner, bench |
| TBD-6 | Beep on and off times | 0.4 s on, 0.4 s off, settings `beepOnMs` and `beepOffMs` | Firmware design |
| TBD-7 | Fuel smoothing time constant | 20 s, setting `fuelTau` | VS-7 |
| TBD-8 | Low-fuel threshold | 20 % (mockup color change). Manual reserve is 10 of 60 L, or 17 % (p.2-2) | Owner |
| TBD-9 | GPX transfer method and storage | Built as proposed: stored in the Qualia's flash, downloaded over the dash's own Wi-Fi with the engine stopped | Owner to confirm |
| TBD-10 | Lean and g-force accuracy | None | Owner |
| TBD-11 | Hose spray duration and direction | None | Owner |
| TBD-12 | Paddle factor | 2 Hz per mph (simulator) | VS-9 |
| TBD-13 | Whether paddle speed replaces GPS speed when lock is lost | Shows "--". The setting `paddleBackup` shows paddle speed instead | Owner |
| TBD-14 | Water-temperature color thresholds | 180 °F amber (mockup) | Owner |
| TBD-15 | Housing and window design, including display brightness | None. The display module is 56.2 mm wide, 59.7 mm tall and 2.3 mm thick, plus its ribbon cable (Adafruit drawing) | Display in hand |
| TBD-16 | Stock connector details: part number of the green connector (it is a socket), and the cavity position of every wire | See 6.6 | Markings on the housings; the owner's own meter and ski plugs |
| TBD-17 | Rpm above which the engine counts as started | None; 800 rpm proposed, plus the 10 s rule in 2.2. The simulator cranks at 300 rpm and idle is 1,350 rpm | VS-3, or about 60 % of the VS-6 trolling reading |

### 9.3 Assumptions

| ID | Assumption |
|---|---|
| A-1 | The meter's supply wire is live with the ski off, as the schematic states (VS-1) |
| A-2 | The CDI warning lines pull to ground and otherwise float (VS-8) |
| A-3 | The added water-temperature probe is for display only. Overheat alerts come from the CDI lines |
| A-4 | A start press that cranks but does not start the engine is handled as `buttonWake`, using the TBD-17 threshold |
| A-5 | If a wake input returns during shutdown, the firmware re-asserts HOLD or restarts |
| A-6 | Fuel full is 0 Ω, inferred from the manual (AN-3) |
| A-7 | All values marked (P) or PROP are proposals awaiting owner agreement |
