package DashBehavior {
    doc /* Software functions (spec 5.9) and state machines (spec section 2). All of it is
         * planned; no dash firmware exists yet. */

    private import ScalarValues::*;
    private import DashUnits::*;
    private import USCustomaryUnits::mph;
    private import DashItems::*;
    private import DashInterfaces::PressPort;

    // ---- Power and supervision ----------------------------------------------

    action def ManagePower {
        doc /* Raises and drops HOLD and steps through DashModes. */
        in item readings : SensorReadings;
        in attribute tachPulsesPresent : Boolean;
        out item holdCommand : LogicSignal;
        out attribute showSummary : Boolean { doc /* True in afterRideSummary. */ }
        out attribute showStatus : Boolean { doc /* True in buttonWake. */ }
        out attribute saveRequested : Boolean { doc /* True on entry to shuttingDown. */ }
    }

    action def SuperviseFirmware {
        doc /* Watchdog that releases HOLD after a hang (PWR-15). Proposed; the source has none. */
        in attribute isAlive : Boolean { doc /* Set by the main loop on each pass. */ }
        out attribute releaseHold : Boolean { doc /* Cleared by the restart that it causes. */ }
        attribute hangTimeout : DurationValue default 30 [s] {
            doc /* Upper bound from PWR-15; the chosen timeout must be shorter. */
            @ValueStatus { kind = (ValueStatusKind::limit, ValueStatusKind::proposed); specRef = "PWR-15"; }
        }
    }

    // ---- Sensing ------------------------------------------------------------

    action def MeasureEngineSpeed {
        doc /* Counts tach pulses and decides whether the engine is turning. */
        in item tachLogic : PulseSignal;
        out attribute rpm : FrequencyValue = tachLogic.frequency / pulsesPerRev;
        out attribute timeSinceTachPulse : DurationValue;
        out attribute tachPulseDuration : DurationValue { doc /* How long pulses have been present without a gap. */ }
        out attribute tachPulsesPresent : Boolean = timeSinceTachPulse < engineStopDetectTime;
        attribute pulsesPerRev : Real default 3.0 {
            doc /* Stored and adjustable (SNS-3). 3 is the simulator's stand-in. */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-1"; }
        }
        attribute engineStopDetectTime : DurationValue default 2 [s] {
            doc /* Time without a pulse that counts as engine stopped. */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::proposed); specRef = "TBD-4"; }
        }
    }

    action def MeasurePaddleSpeed {
        doc /* Counts paddle pulses and applies the learned factor. */
        in item paddleLogic : PulseSignal;
        in attribute distancePerPulse : LengthValue;
        out attribute paddleSpeed : SpeedValue = paddleLogic.frequency * distancePerPulse;
    }

    action def LearnPaddleFactor {
        doc /* Compares paddle pulses with GPS speed on straight, steady runs. */
        in item paddleLogic : PulseSignal;
        in attribute gpsSpeed : SpeedValue;
        in attribute hasGpsLock : Boolean;
        out attribute distancePerPulse : LengthValue default 1 [mph] / initialPulseRatePerMph {
            doc /* Water distance per pulse: the inverse of the paddle factor. */
        }
        attribute initialPulseRatePerMph : FrequencyValue default 2 [Hz] {
            doc /* Paddle factor before learning: pulse rate at 1 mph. Simulator's stand-in. */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-12"; }
        }
    }

    action def ReadGps {
        doc /* Reads speed, position and lock state from the GPS receiver. */
        in item gpsData : I2cData;
        out attribute gpsSpeed : SpeedValue;
        out attribute hasGpsLock : Boolean;
        out attribute latitude : AngularMeasureValue;
        out attribute longitude : AngularMeasureValue;
    }

    action def ReadAnalogInputs {
        doc /* Converts the four ADC channels to fuel, oil, battery and water temperature. */
        in attribute fuelVoltage : ElectricPotentialDifferenceValue { doc /* ain0 */ }
        in attribute oilVoltage : ElectricPotentialDifferenceValue { doc /* ain1 */ }
        in attribute batterySenseVoltage : ElectricPotentialDifferenceValue { doc /* ain2 */ }
        in attribute probeVoltage : ElectricPotentialDifferenceValue { doc /* ain3 */ }
        out attribute fuelLevel : Real { doc /* Smoothed, 0 to 1. */ }
        out attribute oilLevel : OilLevelKind =
            if oilVoltage < oilFullMidThreshold ? OilLevelKind::full
            else if oilVoltage < oilMidLowThreshold ? OilLevelKind::mid
            else OilLevelKind::low {
                doc /* An open sensor reads 3.3 V and so decodes as low (SNS-11). */
            }
        out attribute batteryVoltage : ElectricPotentialDifferenceValue =
            batterySenseVoltage * batteryGain + batteryOffset;
        out attribute waterTemperature : ThermodynamicTemperatureValue;

        attribute fuelFullResistance : ResistanceValue default 0 ['Ω'] {
            doc /* Stored end point. Which end is full is inferred from the manual. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "A-6"; }
        }
        attribute fuelEmptyResistance : ResistanceValue default 780 ['Ω'] {
            doc /* Stored end point, to be calibrated on the ski (VS-7). */
            @ValueStatus { kind = ValueStatusKind::nominal; specRef = "AN-3"; }
        }
        attribute fuelSmoothingTime : DurationValue {
            doc /* Time constant that hides wave motion. No value in any source. */
            @ValueStatus { kind = ValueStatusKind::tbd; specRef = "TBD-7"; }
        }
        attribute oilFullMidThreshold : ElectricPotentialDifferenceValue default 0.15 [V] {
            doc /* About midway between the full (0 V) and mid (0.30 V) readings. */
            @ValueStatus { kind = ValueStatusKind::proposed; specRef = "SNS-10, AN-3"; }
        }
        attribute oilMidLowThreshold : ElectricPotentialDifferenceValue default 0.53 [V] {
            doc /* About midway between the mid (0.30 V) and low (0.76 V) readings. */
            @ValueStatus { kind = ValueStatusKind::proposed; specRef = "SNS-10, AN-3"; }
        }
        attribute batteryGain : Real default 5.7 {
            doc /* Divider ratio before calibration (AN-4). */
            @ValueStatus { kind = ValueStatusKind::nominal; specRef = "AN-4"; }
        }
        attribute batteryOffset : ElectricPotentialDifferenceValue default 0.4 [V] {
            doc /* Adds back the drop across D1 before calibration (OI-4). */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "AN-4, OI-4"; }
        }
    }

    action def ReadSwitchInputs {
        doc /* Reads the expander. Its inputs are active low, so true here means pin low. */
        in item expanderData : I2cData;
        out attribute oh1Active : Boolean;
        out attribute oh2Active : Boolean;
        out attribute exhActive : Boolean;
        out attribute startPressed : Boolean;
        out attribute modePressed : Boolean;
        out attribute tripPressed : Boolean;
    }

    action def ReadImu {
        doc /* Reads lean and g-force and corrects for a tilted mount. */
        in item imuData : I2cData;
        in attribute mountTilt : AngularMeasureValue { doc /* Stored at installation. */ }
        out attribute leanAngle : AngularMeasureValue;
        out attribute gForce : AccelerationValue;
    }

    // ---- Alarms -------------------------------------------------------------

    action def EvaluateAlarms {
        doc /* Gates the CDI lines on tach pulses (ALM-6) and picks the most serious alert. */
        in attribute tachPulsesPresent : Boolean;
        in attribute oh1Active : Boolean;
        in attribute oh2Active : Boolean;
        in attribute exhActive : Boolean;
        in attribute oilLevel : OilLevelKind;
        in attribute fuelLevel : Real;
        out attribute overheat1Alert : Boolean = tachPulsesPresent and oh1Active;
        out attribute overheat2Alert : Boolean = tachPulsesPresent and oh2Active;
        out attribute exhaustAlert : Boolean = tachPulsesPresent and exhActive;
        out attribute lowOilAlert : Boolean = oilLevel == OilLevelKind::low;
        out attribute lowFuelAlert : Boolean = fuelLevel < lowFuelThreshold;
        out attribute beepPattern : BeepPatternKind =
            if overheat2Alert ? BeepPatternKind::steady
            else if overheat1Alert or exhaustAlert or lowOilAlert or lowFuelAlert
                ? BeepPatternKind::intermittent
            else BeepPatternKind::silent;
        attribute lowFuelThreshold : Real default 0.20 {
            doc /* Fraction of full. The mockup changes color here; no sourced alarm level. */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-8"; }
        }
    }

    action def DriveBuzzer {
        doc /* Turns the chosen pattern into the buzzer command. */
        in attribute beepPattern : BeepPatternKind;
        out item buzzerCommand : LogicSignal;
        attribute beepOnTime : DurationValue {
            doc /* No value in any source. */
            @ValueStatus { kind = ValueStatusKind::tbd; specRef = "TBD-6"; }
        }
        attribute beepOffTime : DurationValue {
            doc /* No value in any source. */
            @ValueStatus { kind = ValueStatusKind::tbd; specRef = "TBD-6"; }
        }
    }

    // ---- Display and data ---------------------------------------------------

    action def RenderDisplay {
        doc /* Draws the gauges, alerts and ride summary. Shows "--" for speed without GPS lock. */
        in item readings : SensorReadings;
        in item totals : RideTotals;
        in attribute topSpeed : SpeedValue;
        in attribute showSummary : Boolean;
        in attribute showStatus : Boolean { doc /* Fuel, hours and the last ride (DSP-13). */ }
        in attribute nextScreenRequested : Boolean { doc /* BTN1 changes the screen (DSP-14). */ }
        in attribute overheat1Alert : Boolean;
        in attribute overheat2Alert : Boolean;
        in attribute exhaustAlert : Boolean;
        in attribute lowOilAlert : Boolean;
        in attribute lowFuelAlert : Boolean;
        out item pixelData : PixelData;
        attribute tachAmber : FrequencyValue default 6000 [min^-1] {
            doc /* Mockup value. */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-2"; }
        }
        attribute tachRed : FrequencyValue default 7000 [min^-1] {
            doc /* Mockup value. It is also the rated full-throttle speed, so red would be normal. */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-2"; }
        }
    }

    action def AccumulateTotals {
        doc /* Adds up engine hours, odometer and trip, and keeps the top speed. */
        in item readings : SensorReadings;
        in attribute tachPulsesPresent : Boolean;
        in item restoredTotals : RideTotals;
        in attribute tripResetRequested : Boolean;
        out item totals : RideTotals;
        out attribute topSpeed : SpeedValue;
    }

    action def PersistTotalsToFlash {
        doc /* Saves totals often enough to meet DAT-1, and restores them at boot. */
        in item totals : RideTotals;
        in attribute saveRequested : Boolean;
        out item restoredTotals : RideTotals;
        attribute saveInterval : DurationValue default 30 [s] {
            doc /* Half of the 60 s that DAT-1 allows, which leaves time for the write. */
            @ValueStatus { kind = ValueStatusKind::proposed; specRef = "DAT-1"; }
        }
    }

    action def HandleButtons {
        doc /* Turns presses into a screen change or a trip reset. */
        in attribute modePressed : Boolean;
        in attribute tripPressed : Boolean;
        out attribute nextScreenRequested : Boolean;
        out attribute tripResetRequested : Boolean;
    }

    action def LogRide {
        doc /* Records the ride track. Storage is TBD-9. */
        in item readings : SensorReadings;
        in attribute latitude : AngularMeasureValue;
        in attribute longitude : AngularMeasureValue;
        out item rideLog : GpxFile;
    }

    action def ExportGpx {
        doc /* Offers a ride file for download. The transfer method is TBD-9. */
        in item rideLog : GpxFile;
        out item gpxFile : GpxFile;
    }

    // ---- Operating modes ----------------------------------------------------

    state def DashModes {
        doc /* Operating modes, transitions T1 to T16 (spec 2.2). The off and waking states
             * belong to the hardware latch; firmware runs from late in waking onward.
             *
             * Two transitions are split because a SysML transition has one source:
             * T12 (two sources) and T15 and T16 (one per source state). */

        in item startSignal : SwitchedVoltage;
        in item tachPulses : PulseSignal;
        in item batteryPower : ElectricPower;
        port modeButton : PressPort { doc /* BTN1. */ }
        in attribute tachPulsesPresent : Boolean;
        in attribute batteryVoltage : ElectricPotentialDifferenceValue;
        in attribute wakeVoltage : ElectricPotentialDifferenceValue { doc /* Voltage on the WAKE node (C2). */ }
        inout item holdCommand : LogicSignal;
        in item totals : RideTotals;
        in attribute rpm : FrequencyValue;
        in attribute tachPulseDuration : DurationValue;
        in attribute bootComplete : Boolean { doc /* Firmware is up. Never true if boot fails; false again after a restart. */ }
        in attribute watchdogExpired : Boolean { doc /* From SuperviseFirmware (PWR-15). The restart it causes drops HOLD. */ }
        out attribute showSummary : Boolean;
        out attribute showStatus : Boolean { doc /* True in buttonWake (DSP-13). */ }
        out attribute saveRequested : Boolean;
        attribute wakeWasCharged : Boolean := false;

        // Timings
        attribute afterRideDelay : DurationValue default 60 [s] {
            doc /* Engine stop to shutdown (T11, PWR-6). */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-6"; }
        }
        attribute engineStopDetectTime : DurationValue default 2 [s] {
            doc /* Time without tach pulses that means engine stopped (T9). */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::proposed); specRef = "TBD-4"; }
        }
        attribute summaryTime : DurationValue = afterRideDelay - engineStopDetectTime {
            doc /* Time in afterRideSummary. The 60 s runs from engine stop, not from its detection. */
        }
        attribute buttonWakeTimeout : DurationValue default 60 [s] {
            doc /* Time in buttonWake before shutdown (T8). */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::proposed); specRef = "TBD-3"; }
        }
        attribute holdDeadline : DurationValue default 1 [s] {
            doc /* Firmware must raise HOLD within this time of 5 V coming up (T4, T5). */
            @ValueStatus { kind = ValueStatusKind::limit; specRef = "PWR-3"; }
        }
        attribute wakeHoldTime : DurationValue default 7 [s] {
            doc /* Expected time from release of the wake input until WAKE falls below
                 * wakeThreshold (T6). 6.2 to 7.9 s expected. */
            @ValueStatus { kind = (ValueStatusKind::designTarget, ValueStatusKind::calculated); specRef = "AN-1"; }
        }

        // Levels
        attribute lowBatteryThreshold : ElectricPotentialDifferenceValue default 10 [V] {
            doc /* Shutdown level with the engine stopped (T12). Owner decision. */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-14"; }
        }
        attribute lowBatteryDelay : DurationValue default 10 [s] {
            doc /* How long the battery must stay below lowBatteryThreshold (T12). Owner decision. */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-14"; }
        }
        attribute wakeThreshold : ElectricPotentialDifferenceValue default 2.1 [V] {
            doc /* Typical gate threshold of Q2; 0.8 to 3.0 V across parts. */
            @ValueStatus { kind = ValueStatusKind::datasheet; specRef = "AN-1"; }
        }
        attribute tachWakeLevel : ElectricPotentialDifferenceValue default 3.6 [V] {
            doc /* Pulse swing that holds a typical Q2 on at idle speed, 67.5 Hz. A worst-case Q2
                 * needs about 4.6 V (OI-19). A steady level has no effect, because C7 blocks it. */
            @ValueStatus { kind = ValueStatusKind::calculated; specRef = "AN-9"; }
        }

        attribute engineStartedSpeed : FrequencyValue default 800 [min^-1] {
            doc /* Between cranking (300 rpm on the simulator) and idle (1,350 rpm). */
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::proposed); specRef = "TBD-17"; }
        }

        attribute engineStartedTime : DurationValue default 10 [s] {
            doc /* Longer than a normal crank. */
            @ValueStatus { kind = ValueStatusKind::proposed; specRef = "TBD-17"; }
        }
        attribute minWakePress : DurationValue default 0.1 [s] {
            doc /* Shortest press that is sure to charge C2 (PWR-4). */
            @ValueStatus { kind = ValueStatusKind::proposed; specRef = "PWR-4"; }
        }

        // Conditions
        attribute engineStarted : Boolean = tachPulsesPresent
            and (rpm > engineStartedSpeed or tachPulseDuration > engineStartedTime) {
                doc /* The time covers a wrong pulses-per-rev setting, which could make idle read low. */
            }
        attribute supplyPresent : Boolean = batteryPower.voltage > 0 [V];
        attribute tachDrivesWake : Boolean = tachPulses.frequency > 0 [Hz] and tachPulses.amplitude >= tachWakeLevel;
        attribute wakeDischarged : Boolean = wakeVoltage < wakeThreshold;
        attribute lowBatteryDuration : DurationValue {
            doc /* How long batteryVoltage has stayed below lowBatteryThreshold without a break.
                 * Zero while the start signal is active or tach pulses are present. */
        }
        attribute batteryLow : Boolean = lowBatteryDuration >= lowBatteryDelay;

        entry; then off;

        state off {
            doc /* Q1 off, 5 V absent, leakage only. R6 pulls HOLD low. */
            entry action releaseHold { assign holdCommand.isHigh := false; }
        }

        state waking {
            doc /* WAKE holds Q1 on while the Qualia boots. The firmware then raises HOLD, which must
                 * happen within holdDeadline. If boot never completes, HOLD stays low and T6 fires. */
            entry action startWaking {
                assign holdCommand.isHigh := false;
                then assign wakeWasCharged := false;
                then assign saveRequested := false;
                then assign showSummary := false;
                then assign showStatus := false;
            }
            do action bootAndArm {
                action raiseHold {
                    accept when bootComplete;
                    then assign holdCommand.isHigh := true;
                }
                action armT6 {
                    doc /* C2 starts out empty, so T6 waits until it has charged once. */
                    accept when not wakeDischarged;
                    then assign wakeWasCharged := true;
                }
            }
        }

        state running {
            doc /* HOLD high and tach pulses present. Full gauges and warnings. */
        }

        state afterRideSummary {
            doc /* Engine stopped after a ride. Summary shown, CDI warnings ignored. */
            entry action startSummary { assign showSummary := true; }
            exit action endSummary { assign showSummary := false; }
        }

        state buttonWake {
            doc /* HOLD high, engine not started: shows fuel, hours and the last ride (DSP-13). Also
                 * where a failed start stays (A-4). */
            entry action startStatus { assign showStatus := true; }
            exit action endStatus { assign showStatus := false; }
        }

        state shuttingDown {
            doc /* Totals are saved, then HOLD is driven low. The save step is proposed (PROP). */
            entry action saveAndRelease {
                assign saveRequested := true;
                then action saveTotals : PersistTotalsToFlash {
                    in item totals = DashModes::totals;
                    in attribute saveRequested = true;
                }
                then assign holdCommand.isHigh := false;
            }
        }

        // From off
        transition T1 first off accept when startSignal.isActive if supplyPresent then waking;
        transition T2 first off accept press : ButtonPress via modeButton if supplyPresent then waking;
        transition T3 first off accept when tachDrivesWake if supplyPresent then waking;

        // From waking
        transition T4 first waking accept when holdCommand.isHigh if engineStarted then running;
        transition T5 first waking accept when holdCommand.isHigh if not engineStarted then buttonWake;
        transition T6 first waking accept when wakeWasCharged and wakeDischarged if not holdCommand.isHigh then off {
            doc /* The time counts from release of the wake input, not from entry to waking, so the
                 * trigger is the WAKE level. wakeHoldTime gives the resulting delay. */
        }

        transition T6_noCharge first waking accept after minWakePress if not wakeWasCharged then off {
            doc /* T6 for a tap too short to charge C2. */
        }

        // From buttonWake
        transition T7 first buttonWake accept when engineStarted then running;
        transition T8 first buttonWake accept after buttonWakeTimeout then shuttingDown;

        // Between running and the summary
        transition T9 first running accept when not tachPulsesPresent then afterRideSummary;
        transition T10 first afterRideSummary accept when tachPulsesPresent then running;
        transition T11 first afterRideSummary accept after summaryTime then shuttingDown;

        // Low battery, engine stopped
        transition T12_afterRideSummary first afterRideSummary
            accept when batteryLow and not tachPulsesPresent then shuttingDown;
        transition T12_buttonWake first buttonWake
            accept when batteryLow and not tachPulsesPresent then shuttingDown;

        // From shuttingDown
        transition T13 first shuttingDown accept when wakeDischarged if not holdCommand.isHigh then off {
            doc /* A steady tach level does not delay this, because C7 blocks it (AN-9). */
        }
        transition T14 first shuttingDown
            accept when startSignal.isActive or tachDrivesWake then waking {
            doc /* Assumed behavior (A-5): the firmware raises HOLD again or restarts. */
        }
        transition T14_button first shuttingDown accept press : ButtonPress via modeButton then waking {
            doc /* T14 for BTN1, whose trigger is a press rather than a level. */
        }

        // Supply removed: one transition for each powered state
        transition T15_waking first waking accept when not supplyPresent then off;
        transition T15_running first running accept when not supplyPresent then off;
        transition T15_afterRideSummary first afterRideSummary accept when not supplyPresent then off;
        transition T15_buttonWake first buttonWake accept when not supplyPresent then off;
        transition T15_shuttingDown first shuttingDown accept when not supplyPresent then off;

        // Firmware hang: the watchdog drops HOLD. The dash goes off, or restarts if WAKE is charged.
        transition T16_running_off first running accept when watchdogExpired if wakeDischarged then off;
        transition T16_running_restart first running accept when watchdogExpired if not wakeDischarged then waking;
        transition T16_afterRideSummary_off first afterRideSummary accept when watchdogExpired if wakeDischarged then off;
        transition T16_afterRideSummary_restart first afterRideSummary accept when watchdogExpired if not wakeDischarged then waking;
        transition T16_buttonWake_off first buttonWake accept when watchdogExpired if wakeDischarged then off;
        transition T16_buttonWake_restart first buttonWake accept when watchdogExpired if not wakeDischarged then waking;
        transition T16_shuttingDown_off first shuttingDown accept when watchdogExpired if wakeDischarged then off;
        transition T16_shuttingDown_restart first shuttingDown accept when watchdogExpired if not wakeDischarged then waking;
    }

    // ---- Alerts -------------------------------------------------------------

    state def AlertStates {
        doc /* Alert overlay (spec 2.3). CDI lines count only with tach pulses present (ALM-6).
             * The firmware does not run while the dash is off, so no alert can sound then. */

        in attribute tachPulsesPresent : Boolean;
        in attribute oh1Active : Boolean;
        in attribute oh2Active : Boolean;
        in attribute exhActive : Boolean;
        in attribute lowOil : Boolean;
        in attribute lowFuel : Boolean;
        out attribute beepPattern : BeepPatternKind;

        attribute overheat : Boolean = tachPulsesPresent and oh2Active;
        attribute warning : Boolean =
            (tachPulsesPresent and (oh1Active or exhActive)) or lowOil or lowFuel;

        entry; then noAlert;

        state noAlert {
            doc /* No active condition. Buzzer off. */
            entry action setSilent { assign beepPattern := BeepPatternKind::silent; }
        }

        state intermittentWarning {
            doc /* Overheat 1, exhaust temperature, low oil or low fuel. Icon and beeps. */
            entry action setIntermittent { assign beepPattern := BeepPatternKind::intermittent; }
        }

        state overheatAlert {
            doc /* Overheat 2. Full-screen alert and steady tone. */
            entry action setSteady { assign beepPattern := BeepPatternKind::steady; }
        }

        // Overheat 2 wins from every state; a warning starts only without it.
        transition noAlertToOverheat first noAlert accept when overheat then overheatAlert;
        transition noAlertToWarning first noAlert
            accept when warning and not overheat then intermittentWarning;
        transition warningToOverheat first intermittentWarning accept when overheat then overheatAlert;
        transition warningToNoAlert first intermittentWarning
            accept when not warning and not overheat then noAlert;
        transition overheatToWarning first overheatAlert
            accept when not overheat and warning then intermittentWarning;
        transition overheatToNoAlert first overheatAlert
            accept when not overheat and not warning then noAlert;
    }

    // ---- Both regions together ----------------------------------------------

    state def DashOperation parallel {
        doc /* Runs the modes and the alerts side by side, because alerts overlay any screen. */
        state modes : DashModes;
        state alerts : AlertStates {
            in attribute tachPulsesPresent = modes.tachPulsesPresent;
        }
    }
}
