package DashVerification {
    doc
    /*
     * Verification plan (section 8 of the system specification): bench cases VB-1 to VB-28
     * and spring cases VS-1 to VS-11, on the ski. Off-state current is always measured in
     * series with J1-1 only, so that simulator loads are not counted.
     */

    private import ScalarValues::*;
    private import DashParts::ReplacementDash;
    private import DashRequirements::*;

    public import BenchVerification::*;
    public import SpringVerification::*;
    public import VerificationIssueLinks::*;

    metadata def VerificationInfo {
        doc /* Phase and status of a verification case. */
        attribute phase : PhaseKind;
        attribute isProposed : Boolean { doc /* True when the case is a proposed addition to the source test plan. */ }
        attribute blockedBy : String[0..*] { doc /* IDs of open items that stop the case from passing as written. */ }
    }

    metadata def <helpsResolve> HelpsResolve {
        doc /* The client verification case provides evidence for closing the supplier open item, TBD or assumption. */
        :>> annotatedElement : SysML::Dependency;
    }

    package BenchVerification {
        doc /* Section 8.1, on the bench. */

        verification def <'VB-1'> VerifyOffCurrent {
            doc
            /*
             * Dash off, 12.6 V supply, multimeter on µA. Pass: under 20 µA. Blocked by OI-2 while the
             * simulator is connected
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify offStateCurrent;
            }
        }
        verification def <'VB-2'> VerifyWake {
            doc
            /*
             * Simulator start, then BTN1, each from off. Pass: 5 V within 0.5 s; Qualia boots and
             * raises HOLD within 1 s of 5 V coming up. Leave it after BTN1: it turns off at the stored
             * timeout. Then crank for under 10 s without starting: no ride summary appears. A phone's
             * slow-motion video can time it (P). Blocked by OI-2
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify startWake;
                verify buttonWake;
                verify firmwareHold;
                verify buttonWakeShutoff;
            }
        }
        verification def <'VB-3'> VerifyAfterRide {
            doc
            /*
             * run ride. Pass: summary shown, off 50 to 70 s after lanyard off, back under 20 µA. Then
             * press BTN1: fuel, hours and the last ride are shown. Blocked by OI-2
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify afterRideShutoff;
                verify offStateCurrent;
                verify rideSummary;
                verify buttonWakeScreen;
                verify keepLastRide;
            }
        }
        verification def <'VB-4'> VerifyCrankingDip {
            doc /* Hold start, drop the supply to 7 V for 2 s. Pass: no reset, or clean recovery with nothing lost */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify crankingDip;
            }
        }
        verification def <'VB-5'> VerifySupplyRange {
            doc /* 16 V for a few minutes, and 11.5 V (P). Pass: works normally, nothing warm */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify supplyRange;
            }
        }
        verification def <'VB-6'> VerifyReversePolarity {
            doc
            /*
             * Unplug the simulator, which would conduct in reverse, and any USB cable. Connect only
             * J1-1 and J1-2, reverse the leads, 100 mA limit. Repeat with the stock buzzer: + to J1-1,
             * − to J1-12. Pass: 1 mA (P) or less both times, then works when corrected
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify reversePolarity;
            }
        }
        verification def <'VB-7'> VerifyTachSweep {
            doc
            /*
             * Jitter off. With JP1 at 12 V, set rpm 1350, 3000, 6000 and 9000, returning to 0 before
             * each. Then run sweep. For the 5 V limit, keep JP1 at 12 V and change the simulator's R1
             * to 3.9 kΩ, so J1-4 peaks at about 5.1 V. Check that peak on the multimeter with the
             * simulator stopped (P). Pass: within 1 % at each point, no dropouts in the sweep at
             * either level
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify tachAccuracy;
                verify tachAmplitude;
            }
        }
        verification def <'VB-8'> VerifyPaddleSweep {
            doc
            /*
             * mph 5, 20, 50, 70. Measure J1-8 with a 1 kΩ load to ground, at 12 V and 16 V supply (P).
             * Pass: matches within 1 mph; 9.5 to 10.5 V
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify paddleSpeed;
                verify paddleSupply;
            }
        }
        verification def <'VB-9'> VerifyWarnings {
            doc
            /*
             * Set oil and fuel to normal levels. run alarms, then each warning with the engine off.
             * Pass: correct icon and beep pattern, steady tone whenever overheat 2 is on; ignored at 0
             * rpm
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify warningLineSensing;
                verify overheat2Alert;
                verify overheat1Warning;
                verify exhaustWarning;
                verify warningGating;
            }
        }
        verification def <'VB-10'> VerifyFuelInput {
            doc
            /*
             * VR1 at 0, 400 and 780 Ω. Pass: 0 Ω reads full, 780 Ω empty, 400 Ω about half; end points
             * stored; low-fuel icon and beeps below the stored threshold. Then turn VR1 back and forth
             * about once a second: the reading stays steady
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify fuelLevel;
                verify fuelSmoothing;
                verify lowFuelWarning;
                verify fuelReadout;
            }
        }
        verification def <'VB-11'> VerifyOilInput {
            doc
            /*
             * SW2 through all positions, then disconnect it (P). Pass: 0 Ω full, 100 Ω mid, 300 Ω low,
             * open low; low raises the warning. The source plan expects the reverse, OI-1
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify oilLevelDecode;
                verify oilSensorOpenIsLow;
                verify lowOilWarning;
                verify oilReadout;
            }
        }
        verification def <'VB-12'> VerifyBatteryReading {
            doc /* 11.5, 12.6 and 14.4 V. Pass: within 0.1 V of the multimeter */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify batteryVoltage;
                verify batteryReadout;
            }
        }
        verification def <'VB-13'> VerifyWaterTemp {
            doc /* Probe in ice water, then boiling water. Pass: 32 °F and about 211 °F, within 3 °F */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify waterTemperature;
                verify waterTempReadout;
            }
        }
        verification def <'VB-14'> VerifyPersistence {
            doc
            /*
             * Hold steady rpm and mph for at least 10 min. Log the totals in seconds from the spare TX
             * pin through a USB-serial adapter, connecting only TX and GND, because a USB cable to the
             * Qualia would keep it powered. Cut power several times at random moments, including
             * during a save. Pass: totals survive, with no more than the last 60 s lost. If the
             * odometer and trip use only GPS speed (TBD-13), they are tested in VB-15
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify persistTotals;
            }
        }
        verification def <'VB-15'> VerifyInCar {
            doc
            /*
             * Drive with the dash on a fused 12 V outlet, simulator supplying rpm. Pass: speed within
             * 2 mph of a phone's GPS at steady speed, GPX downloads and opens, lean and g-force look
             * right. Unplug the power once while moving: the odometer and trip lose no more than the
             * last 60 s
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify gpsSpeed;
                verify speedReadout;
                verify persistTotals;
                verify gpxExport;
                verify leanAngle;
                verify gForce;
            }
        }
        verification def <'VB-16'> VerifySoak {
            doc
            /*
             * loop 1, run ride, overnight. Pass: every cycle wakes and shuts down; no hangs or resets.
             * Blocked by OI-2
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify afterRideShutoff;
            }
        }
        verification def <'VB-17'> VerifySunlight {
            doc
            /*
             * Outdoors at noon, full backlight, through the actual window. Pass: speed and rpm
             * readable at arm's length
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify sunlightReadability;
            }
        }
        verification def <'VB-18'> VerifyHousing {
            doc
            /*
             * Hose spray; 30 min freezer then warm room; 1 h in the sun. Pass: no water, no fogging,
             * still readable
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify sprayResistance;
                verify noFogging;
                verify heatInSun;
            }
        }
        verification def <'VB-19'> VerifyWakeHold {
            doc
            /*
             * Sheet A only: hold Ch at 12 V for about half a second, then release. Pass: 5 V stays on
             * at least 2 s, then goes off. Expect 6 to 13 s
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify minimumWakeHold;
            }
        }
        verification def <'VB-20'> VerifyHoldRelease {
            doc /* Test sketch raises, then drops HOLD. Pass: stays on until HOLD drops */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                doc /* Confirms the HOLD circuit before the real firmware exists. VB-2 times HOLD. No requirement is verified. */
            }
        }
        verification def <'VB-21'> VerifyTachLevelShutoff {
            doc
            /*
             * After the engine stops, unplug the simulator's TACH wire, then hold J1-4 at 0, 5, 12 and
             * 14.4 V DC through a 100 Ω resistor. Take 5 V from the DevKit, and raise the supply for
             * 14.4 V. Pass: still turns off on time. Blocked by OI-2
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify shutoffAnyTachLevel;
            }
        }
        verification def <'VB-22'> VerifyFirmwareFaults {
            doc
            /*
             * Use firmware test commands, never a jumper on the HOLD pin. With tach pulses, command
             * HOLD low: stays on. With no pulses, stop the main loop: HOLD released within 30 s and
             * the dash turns off. Blocked by OI-2
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify engineKeepsPower;
                verify hangRelease;
            }
        }
        verification def <'VB-23'> VerifyTachHighAmplitude {
            doc
            /*
             * Power the dash and simulator from a separate 12 V battery or adapter; never put 30 V on
             * J1-1, because D2 conducts from about 20 V. Move the simulator's ULN2003A pin 9 (COM) and
             * the top of R1 from 12 V to the bench supply, use a 1 W R1, and unplug the start relay.
             * Join the two negatives. At 30 V, J1-4 peaks at about 21 V. Pass: counts correctly, R7
             * not overheated. AN-6 covers the rest up to 40 V
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; }
            subject dash : ReplacementDash;
            objective {
                verify tachAmplitude;
            }
        }
        verification def <'VB-24'> VerifyBuzzerLoad {
            doc /* Resistive load drawing 150 mA in place of the buzzer. Pass: Q4 not hot; record its voltage drop */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; }
            subject dash : ReplacementDash;
            objective {
                verify buzzerDrive;
            }
        }
        verification def <'VB-25'> VerifyScreenContent {
            doc
            /*
             * Walk through every screen with BTN1, GPS disconnected and connected; operate BTN2;
             * change pulses per rev and check the reading follows
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; }
            subject dash : ReplacementDash;
            objective {
                verify tachPulsesPerRev;
                verify speedReadout;
                verify noLockIndication;
                verify perimeterTach;
                verify tachColorZones;
                verify engineHoursReadout;
                verify tripAndTopSpeed;
                verify screenChange;
                verify tripReset;
            }
        }
        verification def <'VB-26'> InspectBuild {
            doc /* Inspect against the schematic and parts list */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; }
            subject dash : ReplacementDash;
            objective {
                verify surgeClamp;
                verify inputFusing;
                verify optoIsolation;
                verify stockConnectors;
                verify perfboardBuild;
                verify simpleTestEquipment;
                verify displayModule;
            }
        }
        verification def <'VB-27'> VerifyLowBatteryShutoff {
            doc /* Engine stopped, lower the supply below the threshold. Pass: shuts down early. Blocked by OI-2 */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; blockedBy = "OI-2"; }
            subject dash : ReplacementDash;
            objective {
                verify lowBatteryShutoff;
            }
        }
        verification def <'VB-28'> VerifySimulatorCoverage {
            doc
            /*
             * Check that every J1 signal can be driven or loaded on the bench. J1-8 uses the VB-8
             * load, since the simulator does not connect to it
             */
            @VerificationInfo { phase = PhaseKind::bench; isProposed = true; }
            subject dash : ReplacementDash;
            objective {
                verify benchTestable;
            }
        }
    }

    package SpringVerification {
        doc /* Section 8.2, on the ski. */

        verification def <'VS-1'> CheckConstantPower {
            doc /* Supply wire to B on the ski's 6-pin connector, ski off: about 12.5 V */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                doc /* Confirms assumption A-1. No requirement is verified. */
            }
        }
        verification def <'VS-2'> CheckStartWire {
            doc
            /*
             * Ch to B while pressing start, lanyard attached: about 12 V pressed, 0 V released. This
             * cranks the engine
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                doc /* Confirms the start-wire input. No requirement is verified. */
            }
        }
        verification def <'VS-3'> CheckTachWire {
            doc
            /*
             * G to B at idle: record DC, AC and Hz. For cranking, film the meter or use its MIN/MAX
             * function, since the engine fires quickly
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                doc /* Confirms the tach input. No requirement is verified. */
            }
        }
        verification def <'VS-4'> CheckSenders {
            doc /* Fuel and oil resistance to B, with tank levels noted */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                doc /* Confirms the fuel and oil inputs. No requirement is verified. */
            }
        }
        verification def <'VS-5'> CheckStockBuzzer {
            doc /* 12 V across it, current in series: sounds, under 150 mA */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                doc /* Confirms the buzzer load. No requirement is verified. */
            }
        }
        verification def <'VS-6'> CalibrateTach {
            doc
            /*
             * Set pulses per rev so that the ski reads 1,350 ±50 rpm at trolling speed, warm and in
             * the water (MAN p.3-8)
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify tachPulsesPerRev;
            }
        }
        verification def <'VS-7'> CalibrateFuel {
            doc /* Confirm which end is full, store the end points, watch for slosh */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify fuelLevel;
                verify fuelSmoothing;
            }
        }
        verification def <'VS-8'> CheckCdiLines {
            doc
            /*
             * Adapted from the manual's checks (MAN p.7-38, 7-39), which are done without the engine.
             * Engine running, dash connected: first measure each Gy wire to B, about 12 V expected.
             * Then connect each to B through a 470 Ω, ½ W resistor, never directly, in case the CDI
             * drives the line. Pass: overheat 1 and exhaust show an icon with intermittent beeps;
             * overheat 2 shows the full-screen alert with a steady tone, through the stock buzzer
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify warningLineSensing;
                verify overheat2Alert;
                verify overheat1Warning;
                verify exhaustWarning;
                verify buzzerDrive;
            }
        }
        verification def <'VS-9'> LearnPaddle {
            doc
            /*
             * Straight, steady runs. Pass: paddle factor converges to GPS, and GPS speed is within 2
             * mph of a phone's GPS
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify paddleAutoCal;
                verify gpsSpeed;
            }
        }
        verification def <'VS-10'> VerifyFirstRide {
            doc
            /*
             * First ride. Pass: wakes on the start button, connectors fit, rpm steady at high speed
             * with no false warnings or resets, oil reading matches the tank, off 50 to 70 s after the
             * engine stops
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = false; }
            subject dash : ReplacementDash;
            objective {
                verify ignitionNoise;
                verify stockConnectors;
                verify startWake;
                verify afterRideShutoff;
                verify shutoffAnyTachLevel;
                verify tachAmplitude;
                verify oilLevelDecode;
            }
        }
        verification def <'VS-11'> CheckEngineOffLevels {
            doc
            /*
             * Do before connecting the dash. Engine off, measure G and the three Gy lines to B. After
             * installing, repeat the off-current check
             */
            @VerificationInfo { phase = PhaseKind::onSki; isProposed = true; }
            subject dash : ReplacementDash;
            objective {
                verify offStateCurrent;
                verify shutoffAnyTachLevel;
            }
        }
    }

    package VerificationIssueLinks {
        doc /* Links from verification cases to open items, TBDs and assumptions. */

        #affectedBy dependency from VerifyTachSweep to 'OI-9';
        #affectedBy dependency from VerifyReversePolarity to 'OI-7';
        #affectedBy dependency from VerifyOilInput to 'OI-1';
        #affectedBy dependency from VerifyTachHighAmplitude to 'OI-3';
        #affectedBy dependency from VerifyTachHighAmplitude to 'OI-15';
        #affectedBy dependency from VerifyBuzzerLoad to 'OI-8';
        #affectedBy dependency from VerifyAfterRide to 'OI-2';
        #affectedBy dependency from VerifySoak to 'OI-2';
        #affectedBy dependency from VerifyLowBatteryShutoff to 'TBD-5';
        #affectedBy dependency from VerifyLowBatteryShutoff to 'OI-17';
        #affectedBy dependency from VerifyLowBatteryShutoff to 'OI-2';
        #affectedBy dependency from VerifyWake to 'TBD-3';
        #affectedBy dependency from VerifyWake to 'OI-2';
        #affectedBy dependency from VerifyWake to 'TBD-17';
        #affectedBy dependency from VerifyOffCurrent to 'OI-2';
        #affectedBy dependency from VerifyOffCurrent to 'OI-18';
        #affectedBy dependency from VerifyTachLevelShutoff to 'OI-2';
        #affectedBy dependency from VerifyFirmwareFaults to 'OI-2';
        #affectedBy dependency from VerifyHousing to 'TBD-11';

        #helpsResolve dependency from CheckConstantPower to 'A-1';
        #helpsResolve dependency from CheckTachWire to 'TBD-1';
        #helpsResolve dependency from CheckTachWire to 'OI-3';
        #helpsResolve dependency from CheckTachWire to 'TBD-17';
        #helpsResolve dependency from VerifyOffCurrent to 'OI-18';
        #helpsResolve dependency from CheckSenders to 'OI-1';
        #helpsResolve dependency from CalibrateTach to 'TBD-1';
        #helpsResolve dependency from CalibrateFuel to 'TBD-7';
        #helpsResolve dependency from CalibrateFuel to 'A-6';
        #helpsResolve dependency from CheckCdiLines to 'A-2';
        #helpsResolve dependency from LearnPaddle to 'TBD-12';
        #helpsResolve dependency from CheckEngineOffLevels to 'OI-2';
        #helpsResolve dependency from VerifyReversePolarity to 'OI-7';
        #helpsResolve dependency from VerifyBuzzerLoad to 'OI-8';
    }
}
