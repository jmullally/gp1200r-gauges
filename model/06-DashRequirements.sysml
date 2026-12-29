package DashRequirements {
    doc
    /*
     * Requirements for the GP1200R replacement dash (section 4 of the system specification),
     * with stakeholders, use cases, open items, TBDs and assumptions.
     *
     * Each requirement definition has the specification ID as its short name and one usage,
     * named in lowerCamelCase. Attributes named measured..., tested... and similar have no
     * value: a test fills them in by redefining them. Values marked @Proposed have no source
     * and need the owner's agreement.
     */

    private import ScalarValues::*;
    private import ISQ::*;
    private import DashUnits::*;
    private import USCustomaryUnits::*;
    private import ModelingMetadata::Rationale;
    private import ModelingMetadata::StatusKind;
    private import DashItems::OilLevelKind;
    private import DashParts::ReplacementDash;
    private import DashContext::Rider;
    private import DashContext::Ski;
    private import DashContext::PhoneLaptop;
    private import DashContext::SkiSimulator;

    public import StakeholderNeeds::*;
    public import OpenItems::*;
    public import DashUseCases::*;
    public import PowerRequirements::*;
    public import SensingRequirements::*;
    public import AlarmRequirements::*;
    public import DisplayRequirements::*;
    public import DataRequirements::*;
    public import EnvironmentRequirements::*;
    public import DesignConstraints::*;
    public import RequirementIssueLinks::*;

    attribute <rpm> 'revolution per minute' : FrequencyUnit = min^-1;

    enum def PriorityKind { must; should; could; }
    enum def MethodKind { byTest; byDemonstration; byInspection; byAnalysis; }
    enum def PhaseKind {
        bench { doc /* On the bench, without the ski. */ }
        onSki { doc /* On the ski, spring 2027. */ }
    }
    enum def SeverityKind { high; medium; low; }

    metadata def RequirementInfo {
        doc /* Management data from the section 4 tables. */
        attribute priority : PriorityKind;
        attribute methods : MethodKind[1..*];
        attribute phases : PhaseKind[1..*];
        attribute source : String { doc /* Source codes as defined at the top of the specification. */ }
    }

    metadata def Proposed {
        doc /* Marks a value or element that no source states. It needs the owner's agreement (A-7). */
    }

    metadata def ToBeDetermined {
        doc /* Marks an attribute that has no agreed value yet. */
        attribute tbdId : String;
    }

    metadata def <affectedBy> AffectedBy {
        doc /* The client requirement or check depends on the supplier open item, TBD or assumption. */
        :>> annotatedElement : SysML::Dependency;
    }

    package StakeholderNeeds {
        part def Owner { doc /* Owner, who is also the builder and rider. */ }
        part def Builder { doc /* Builder and tester, with perfboard, a multimeter and a 3D printer. */ }

        part owner : Owner;
        part builder : Builder;

        concern def AutomaticOperation {
            doc /* The dash works without the rider having to switch it on or off. */
            subject dash : ReplacementDash;
            stakeholder owner : Owner;
        }
        concern def NoBatteryDrain {
            doc /* The dash does not drain the battery while the ski is stored. */
            subject dash : ReplacementDash;
            stakeholder owner : Owner;
        }
        concern def CommonParts {
            doc /* The dash can be built from common parts. */
            subject dash : ReplacementDash;
            stakeholder owner : Owner;
        }
        concern def WinterBenchTesting {
            doc /* The dash can be tested on the bench over winter. */
            subject dash : ReplacementDash;
            stakeholder owner : Owner;
        }
        concern def ReadableInSunlight {
            doc /* The display can be read in sunlight. */
            subject dash : ReplacementDash;
            stakeholder rider : Rider;
        }
        concern def TrustworthyWarnings {
            doc /* Warnings can be trusted. */
            subject dash : ReplacementDash;
            stakeholder rider : Rider;
        }
        concern def SimpleTools {
            doc /* Building and testing need only perfboard, a multimeter and a 3D printer, not an oscilloscope or logic analyzer. */
            subject dash : ReplacementDash;
            stakeholder builder : Builder;
        }

        concern automaticOperation : AutomaticOperation;
        concern noBatteryDrain : NoBatteryDrain;
        concern commonParts : CommonParts;
        concern winterBenchTesting : WinterBenchTesting;
        concern readableInSunlight : ReadableInSunlight;
        concern trustworthyWarnings : TrustworthyWarnings;
        concern simpleTools : SimpleTools;
    }

    package OpenItems {
        doc /* Section 9 of the specification. */

        item def OpenItem {
            doc /* A contradiction or design concern. */
            attribute status : StatusKind default StatusKind::open;
            attribute severity : SeverityKind[0..1] { doc /* Not given once the item is closed. */ }
            attribute suggestedAction : String { doc /* For a closed item, how it was resolved. */ }
        }
        item def UndeterminedItem {
            doc /* A value or decision still to be made. */
            attribute currentPlaceholder : String;
            attribute resolvedBy : String;
        }
        item def Assumption {
            doc /* Taken as true until confirmed. */
        }

        item <'OI-1'> oilDecodeReversed : OpenItem {
            doc
            /*
             * Oil decode is reversed. Schematic and simulator call 300 Ω full and 0 Ω low. The manual
             * (p.7-33 drawing, p.7-37 check) shows 0 Ω full and 300 Ω low. As drawn, the dash would
             * show full oil when nearly empty, and bench tests would pass because the simulator has
             * the same error
             */
            attribute :>> severity = SeverityKind::high;
            attribute :>> suggestedAction = "Follow SNS-10. Correct sheet D, the simulator labels and the bench plan. Confirm with VS-4";
        }
        item <'OI-2'> latchMayNeverRelease : OpenItem {
            doc
            /*
             * The latch may never release. Any steady voltage on the tach line holds WAKE on (AN-9).
             * The simulator rests high when stopped, so VB-1, 2, 3, 16, 21, 22 and 27 cannot pass as
             * written. The real CDI's resting level is unknown and could cause battery drain, or make
             * the dash restart over and over, because the resting level also counts as a new wake
             * (T14)
             */
            attribute :>> severity = SeverityKind::high;
            attribute :>> suggestedAction = "Couple tach to WAKE through a capacitor so that only pulses count, and make the simulator rest low (or test both). Add VS-11";
        }
        item <'OI-3'> tachResistorUnderRated : OpenItem {
            doc /* R7 is under-rated. The source calculates 0.7 W at 40 V and picks a ½ W part because of it */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "Use a 1 W part, or show by VS-3 that the level stays below 34 V";
        }
        item <'OI-4'> batterySenseReadsLow : OpenItem {
            doc
            /*
             * Battery sensing taps V12SW, after D1 and Q1, so it reads about 0.4 V low. The source
             * formula omits this
             */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "Calibrate in firmware";
        }
        item <'OI-5'> buttonConnectorTooSmall : OpenItem {
            doc /* J2 is listed as a 2-pin connector but serves two buttons, which need four conductors */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "Choose a 4-pin connector";
        }
        item <'OI-6'> analogInputsNotIsolated : OpenItem {
            doc
            /*
             * The source says optocouplers keep harness spikes from reaching the ESP32. Fuel, oil and
             * battery sensing bypass them, and ground is shared. Fuel and oil also tie to 3V3 through
             * 1 kΩ
             */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "Accept, or add clamp diodes on the two sender inputs";
        }
        item <'OI-7'> buzzerPathBypassesProtection : OpenItem {
            doc
            /*
             * The buzzer path does not pass through F1 or D1. With reversed leads, current can flow
             * through the ESP32's MOSI pin, the 1 kΩ base resistor and Q4 into the buzzer. That could
             * reach about 10 mA, ten times the PWR-11 limit, if the buzzer conducts in reverse
             */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "Measure in VB-6 with the buzzer connected";
        }
        item <'OI-8'> buzzerBaseDriveMarginal : OpenItem {
            doc /* Q4 base drive is marginal at 150 mA (AN-10) */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Measure in VB-24";
        }
        item <'OI-9'> weakTachSignalMarginal : OpenItem {
            doc
            /*
             * Tach on the simulator's 5 V setting is marginal for the PC817 (AN-6), though the source
             * says it is enough
             */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "If VB-7 drops out, lower R7 to 1 kΩ (the source's suggestion), but that worsens OI-3";
        }
        item <'OI-10'> paddleSupplySags : OpenItem {
            doc
            /*
             * The 78L10 needs roughly 2 V of headroom†, so SPD+ sags below 10 V when the battery is
             * under about 12.4 V
             */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "SNS-5 now applies from 12 V up, where about 9.6 V remains. Below that, accept; the engine charges the battery when running";
        }
        item <'OI-11'> tachScaleEndsEarly : OpenItem {
            doc /* The mockup tach ends at 8,000 rpm but tests run to 9,000 */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Decide the scale";
        }
        item <'OI-12'> pigtailUseUnclear : OpenItem {
            doc
            /*
             * The schematic builds the adapter from the dead meter's pigtails, but also says to keep
             * those pigtails as a fallback
             */
            attribute :>> status = StatusKind::closed;
            attribute :>> suggestedAction = "Resolved: the owner is building a new harness with matching connectors (6.6), so the pigtails stay whole";
        }
        item <'OI-13'> usbPortSharedWithPower : OpenItem {
            doc /* The USB-C port is used for power, which may block USB programming while installed */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Decide the update method once the board is in hand";
        }
        item <'OI-14'> fuelReadoutTooFine : OpenItem {
            doc
            /*
             * The fuel sender changes in steps (MAN p.7-32), so the mockup's 1 % fuel readout shows
             * more precision than exists
             */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Show coarser steps";
        }
        item <'OI-15'> supplyCannotReachFortyVolts : OpenItem {
            doc /* The bench supply stops at 30 V, so 40 V tach tolerance cannot be fully tested */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Rely on AN-6";
        }
        item <'OI-16'> offMeansLeakageOnly : OpenItem {
            doc /* README says "no power when off". The design draws leakage, under 20 µA */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Treat under 20 µA as meeting the need (AN-7)";
        }
        item <'OI-17'> lowBatteryCutoffInNormalRange : OpenItem {
            doc
            /*
             * The proposed 11.5 V low-battery cutoff (TBD-5) equals the bottom of the normal supply
             * range (PWR-9), and cranking dips well below it (PWR-10). The dash could shut off when it
             * should not
             */
            attribute :>> severity = SeverityKind::medium;
            attribute :>> suggestedAction = "Owner to choose a cutoff clear of 11.5 V, or narrow PWR-9 to engine running. Make the delay longer than cranking, and ignore the cutoff while start is pressed";
        }
        item <'OI-18'> inputCapacitorMayLeak : OpenItem {
            doc /* C1 is always connected and may leak more than the 20 µA allowed when off (AN-7) */
            attribute :>> severity = SeverityKind::low;
            attribute :>> suggestedAction = "Buy a low-leakage part, let it settle for a few minutes, and measure in VB-1";
        }

        item <'TBD-1'> tachSignalCharacteristics : UndeterminedItem {
            doc /* Tach pulses per rev, and G waveform and amplitude */
            attribute :>> currentPlaceholder = "3 (simulator)";
            attribute :>> resolvedBy = "VS-3, VS-6";
        }
        item <'TBD-2'> tachColorMarks : UndeterminedItem {
            doc /* Amber and red tach marks */
            attribute :>> currentPlaceholder = "6,000 and 7,000 rpm (mockup). The manual rates maximum output at 7,000 rpm (p.2-1), so this red mark would show at normal full throttle";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-3'> buttonWakeTimeout : UndeterminedItem {
            doc /* Button-wake timeout */
            attribute :>> currentPlaceholder = "None; 60 s proposed";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-4'> engineStoppedDetectionTime : UndeterminedItem {
            doc /* How long without tach pulses means engine stopped */
            attribute :>> currentPlaceholder = "None; 2 s proposed";
            attribute :>> resolvedBy = "Firmware design";
        }
        item <'TBD-5'> lowBatteryVoltage : UndeterminedItem {
            doc /* Low-battery shutoff voltage */
            attribute :>> currentPlaceholder = "None; 11.5 V proposed, with a delay. See OI-17";
            attribute :>> resolvedBy = "Owner, bench";
        }
        item <'TBD-6'> beepTiming : UndeterminedItem {
            doc /* Beep on and off times */
            attribute :>> currentPlaceholder = "None. Mockup blinks at 0.4 s";
            attribute :>> resolvedBy = "Firmware design";
        }
        item <'TBD-7'> fuelSmoothingTime : UndeterminedItem {
            doc /* Fuel smoothing time constant */
            attribute :>> currentPlaceholder = "None";
            attribute :>> resolvedBy = "VS-7";
        }
        item <'TBD-8'> lowFuelLevel : UndeterminedItem {
            doc /* Low-fuel threshold */
            attribute :>> currentPlaceholder = "20 % (mockup color change). Manual reserve is 10 of 60 L, or 17 % (p.2-2)";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-9'> gpxTransferMethod : UndeterminedItem {
            doc /* GPX transfer method and storage */
            attribute :>> currentPlaceholder = "None; Wi-Fi download proposed";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-10'> motionAccuracy : UndeterminedItem {
            doc /* Lean and g-force accuracy */
            attribute :>> currentPlaceholder = "None";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-11'> hoseSprayDuration : UndeterminedItem {
            doc /* Hose spray duration and direction */
            attribute :>> currentPlaceholder = "None";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-12'> paddleFactor : UndeterminedItem {
            doc /* Paddle factor */
            attribute :>> currentPlaceholder = "2 Hz per mph (simulator)";
            attribute :>> resolvedBy = "VS-9";
        }
        item <'TBD-13'> speedSourceWithoutLock : UndeterminedItem {
            doc /* Whether paddle speed replaces GPS speed when lock is lost */
            attribute :>> currentPlaceholder = "None; the mockup shows '--'";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-14'> waterTemperatureColors : UndeterminedItem {
            doc /* Water-temperature color thresholds */
            attribute :>> currentPlaceholder = "180 °F amber (mockup)";
            attribute :>> resolvedBy = "Owner";
        }
        item <'TBD-15'> housingDesign : UndeterminedItem {
            doc /* Housing and window design, including display brightness */
            attribute :>> currentPlaceholder = "None";
            attribute :>> resolvedBy = "Display in hand";
        }
        item <'TBD-16'> stockConnectorDetails : UndeterminedItem {
            doc /* Stock connector details: which half the green connector is, and the cavity position of every wire */
            attribute :>> currentPlaceholder = "See 6.6";
            attribute :>> resolvedBy = "Straight-on photos of the open ends; markings on the housings";
        }
        item <'TBD-17'> engineStartedSpeed : UndeterminedItem {
            doc /* Rpm above which the engine counts as started */
            attribute :>> currentPlaceholder = "None; 800 rpm proposed, plus the 10 s rule in 2.2. The simulator cranks at 300 rpm and idle is 1,350 rpm";
            attribute :>> resolvedBy = "VS-3, or about 60 % of the VS-6 trolling reading";
        }

        item <'A-1'> meterSupplyAlwaysLive : Assumption {
            doc /* The meter's supply wire is live with the ski off, as the schematic states (VS-1) */
        }
        item <'A-2'> warningLinesPullToGround : Assumption {
            doc /* The CDI warning lines pull to ground and otherwise float (VS-8) */
        }
        item <'A-3'> probeIsDisplayOnly : Assumption {
            doc /* The added water-temperature probe is for display only. Overheat alerts come from the CDI lines */
        }
        item <'A-4'> failedStartIsButtonWake : Assumption {
            doc
            /*
             * A start press that cranks but does not start the engine is handled as buttonWake, using
             * the TBD-17 threshold
             */
        }
        item <'A-5'> wakeDuringShutdownHandled : Assumption {
            doc /* If a wake input returns during shutdown, the firmware re-asserts HOLD or restarts */
        }
        item <'A-6'> fuelFullIsZeroOhm : Assumption {
            doc /* Fuel full is 0 Ω, inferred from the manual (AN-3) */
        }
        item <'A-7'> proposalsAwaitAgreement : Assumption {
            doc /* All values marked (P) or PROP are proposals awaiting owner agreement */
        }
    }

    package DashUseCases {
        doc /* Section 3 of the specification. */

        use case def <'UC-1'> RideTheSki {
            doc
            /*
             * Press start; the dash wakes, shows live gauges, then shows a summary and turns itself
             * off after the engine stops
             */
            subject dash : ReplacementDash;
            actor rider : Rider;
            objective { doc /* The rider sees live gauges for the whole ride, and the dash turns itself on and off. */ }

            first start;
            then action pressStartButton { doc /* The rider presses start with the lanyard attached. */ }
            then action wakeDash { doc /* The dash powers up and firmware holds the power on. */ }
            then action showLiveGauges { doc /* The dash shows speed, rpm, fuel, oil and warnings while the engine runs. */ }
            then action stopEngine { doc /* The rider stops the engine. */ }
            then action showRideSummary { doc /* The dash shows the ride summary. */ }
            then action turnOffDash { doc /* The dash saves its totals and turns itself off. */ }
            then done;
        }
        use case def <'UC-2'> RespondToWarning {
            doc /* A warning sounds and shows; the rider backs off or stops */
            subject dash : ReplacementDash;
            actor rider : Rider;
            objective { doc /* The rider notices a warning in time to protect the engine. */ }

            first start;
            then action detectWarning { doc /* The dash detects an active warning condition. */ }
            then action alertRider { doc /* The dash shows and sounds the warning. */ }
            then action reduceLoad { doc /* The rider backs off or stops. */ }
            then action clearWarning { doc /* The dash clears the warning when the condition ends. */ }
            then done;
        }
        use case def <'UC-3'> CheckStatusEngineOff {
            doc /* Press BTN1 with the engine off to see fuel, hours or the last ride */
            subject dash : ReplacementDash;
            actor rider : Rider;
            objective { doc /* The rider sees fuel, hours or the last ride without starting the engine. */ }

            first start;
            then action pressModeButton { doc /* The rider presses BTN1 with the engine off. */ }
            then action wakeDash { doc /* The dash powers up. */ }
            then action showStatus { doc /* The dash shows fuel, hours or the last ride. */ }
            then action turnOffDash { doc /* The dash turns itself off after a timeout (TBD-3). */ }
            then done;
        }
        use case def <'UC-4'> ResetTrip {
            doc /* Press BTN2 to reset the trip */
            subject dash : ReplacementDash;
            actor rider : Rider;
            objective { doc /* The trip distance starts again from zero. */ }

            first start;
            then action pressTripButton { doc /* The rider presses BTN2. */ }
            then action resetTripDistance { doc /* The dash sets the trip to zero. */ }
            then action showNewTrip { doc /* The dash shows the reset trip. */ }
            then done;
        }
        use case def <'UC-5'> ExportRide {
            doc /* Get a GPX file of a ride onto a phone or laptop */
            subject dash : ReplacementDash;
            actor rider : Rider;
            actor phoneLaptop : PhoneLaptop;
            objective { doc /* The rider has a GPX file of a ride on a phone or laptop. */ }

            first start;
            then action requestRideFile { doc /* The rider asks for a recorded ride. The transfer method is undecided (TBD-9). */ }
            then action provideGpxFile { doc /* The dash provides the ride as a GPX file. */ }
            then action receiveGpxFile { doc /* The phone or laptop receives the file. */ }
            then done;
        }
        use case def <'UC-6'> CalibrateDash {
            doc /* Set tach pulses per rev and fuel end points; let the paddle factor learn from GPS */
            subject dash : ReplacementDash;
            actor builder : Builder;
            objective { doc /* The dash readings match the ski. */ }

            first start;
            then action setPulsesPerRev { doc /* The builder sets the tach pulses per rev so that idle reads correctly. */ }
            then action setFuelEndPoints { doc /* The builder stores the empty and full fuel points. */ }
            then action learnPaddleSpeedFactor { doc /* The dash learns the paddle factor from GPS on straight, steady runs. */ }
            then done;
        }
        use case def <'UC-7'> BenchTestDash {
            doc /* Plug the ski simulator into J1 and run scenarios */
            subject dash : ReplacementDash;
            actor builder : Builder;
            actor skiSimulator : SkiSimulator;
            objective { doc /* The builder has shown that the dash works without the ski. */ }

            first start;
            then action connectSimulator { doc /* The builder plugs the ski simulator into J1. */ }
            then action runScenario { doc /* The simulator runs a scenario. */ }
            then action compareWithExpected { doc /* The builder compares the dash with the expected result. */ }
            then done;
        }
        use case def <'UC-8'> InstallDash {
            doc /* Check the ski harness with a multimeter, then plug in the adapter harness */
            subject dash : ReplacementDash;
            actor builder : Builder;
            actor ski : Ski;
            objective { doc /* The dash is connected to a ski whose signals are known to be safe for it. */ }

            first start;
            then action checkSkiHarness { doc /* The builder checks the ski harness with a multimeter before connecting the dash. */ }
            then action plugInAdapterHarness { doc /* The builder plugs in the adapter harness. */ }
            then action confirmOperation { doc /* The builder confirms that the dash works. */ }
            then done;
        }

        use case rideTheSki : RideTheSki;
        use case respondToWarning : RespondToWarning;
        use case checkStatusEngineOff : CheckStatusEngineOff;
        use case resetTrip : ResetTrip;
        use case exportRide : ExportRide;
        use case calibrateDash : CalibrateDash;
        use case benchTestDash : BenchTestDash;
        use case installDash : InstallDash;
    }

    package PowerRequirements {
        doc /* Section 4.1 of the specification. */

        requirement def <'PWR-1'> StartWake {
            doc /* The dash shall bring its 5 V rail up within 0.5 s of the start wire (J1-3) going to 12 V. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "Turns on automatically with the ski"; }
            subject dash : ReplacementDash;
            frame automaticOperation;

            attribute maxRiseTime : DurationValue = 0.5 [s];
            attribute measuredRiseTime : DurationValue;
            require constraint riseTimeWithinLimit {
                measuredRiseTime <= maxRiseTime
            }
        }
        requirement def <'PWR-2'> ButtonWake {
            doc /* The dash shall bring its 5 V rail up within 0.5 s of BTN1 being pressed with the engine off. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-E, SCH-BENCH";
            }
            @Rationale { text = "Check fuel, hours or last ride without starting"; }
            subject dash : ReplacementDash;

            attribute maxRiseTime : DurationValue = 0.5 [s];
            attribute measuredRiseTime : DurationValue;
            require constraint riseTimeWithinLimit {
                measuredRiseTime <= maxRiseTime
            }
        }
        requirement def <'PWR-3'> FirmwareHold {
            doc /* The firmware shall drive HOLD high within 1 s of the 5 V rail coming up. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-A";
            }
            @Rationale { text = "Takes over before WAKE decays"; }
            subject dash : ReplacementDash;
            frame automaticOperation;

            attribute maxHoldDelay : DurationValue = 1 [s];
            attribute measuredHoldDelay : DurationValue;
            require constraint holdDelayWithinLimit {
                measuredHoldDelay <= maxHoldDelay
            }
        }
        requirement def <'PWR-4'> MinimumWakeHold {
            doc
            /*
             * The wake latch shall keep the 5 V rail on for at least 2 s after a wake input of at
             * least 11.5 V, applied for at least 0.1 s, is released with HOLD low.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = (MethodKind::byTest, MethodKind::byAnalysis);
                phases = PhaseKind::bench;
                source = "SCH-A, DER AN-1";
            }
            @Rationale { text = "Longer than the 1.5 s that firmware may need. Design target is about 7 s"; }
            subject dash : ReplacementDash;

            attribute minHoldTime : DurationValue = 2 [s] { @Proposed; }
            attribute minWakeVoltage : ElectricPotentialDifferenceValue = 11.5 [V];
            attribute minPressTime : DurationValue = 0.1 [s] { @Proposed; }
            attribute appliedWakeVoltage : ElectricPotentialDifferenceValue;
            attribute pressTime : DurationValue;
            attribute measuredHoldTime : DurationValue;
            assume constraint wakeInputIsValid {
                appliedWakeVoltage >= minWakeVoltage and pressTime >= minPressTime
            }
            require constraint holdTimeAtLeastMinimum {
                measuredHoldTime >= minHoldTime
            }
        }
        requirement def <'PWR-5'> EngineKeepsPower {
            doc /* The dash shall stay powered while tach pulses are present, regardless of the state of HOLD. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-A";
            }
            @Rationale { text = "A firmware fault must not blank the dash underway"; }
            subject dash : ReplacementDash;

            attribute hasTachPulses : Boolean;
            attribute holdIsHigh : Boolean { doc /* Recorded for the test; deliberately absent from the constraint. */ }
            attribute isPowered : Boolean;
            require constraint pulsesKeepPower {
                hasTachPulses implies isPowered
            }
        }
        requirement def <'PWR-6'> AfterRideShutoff {
            doc /* The dash shall switch off its 5 V rail 60 s ±10 s after the engine stops. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-BENCH";
            }
            @Rationale { text = "Shows the summary, then stops drawing current"; }
            subject dash : ReplacementDash;
            frame automaticOperation;
            frame noBatteryDrain;

            attribute shutoffDelay : DurationValue = 60 [s];
            attribute shutoffTolerance : DurationValue = 10 [s] { @Proposed; }
            attribute measuredShutoffDelay : DurationValue;
            require constraint shutoffDelayWithinTolerance {
                measuredShutoffDelay >= shutoffDelay - shutoffTolerance and measuredShutoffDelay <= shutoffDelay + shutoffTolerance
            }
        }
        requirement def <'PWR-7'> OffStateCurrent {
            doc /* The dash shall draw less than 20 µA from a 12.6 V supply when off. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "OWN, SCH-A, SCH-BENCH";
            }
            @Rationale { text = "No parasitic drain"; }
            subject dash : ReplacementDash;
            frame noBatteryDrain;

            attribute testSupplyVoltage : ElectricPotentialDifferenceValue = 12.6 [V];
            attribute maxOffCurrent : ElectricCurrentValue = 20 ['µA'];
            attribute measuredOffCurrent : ElectricCurrentValue;
            require constraint offCurrentBelowLimit {
                measuredOffCurrent < maxOffCurrent
            }
        }
        requirement def <'PWR-8'> ShutoffAnyTachLevel :> AfterRideShutoff {
            doc
            /*
             * The dash shall switch off as in PWR-6 with the tach line resting at any steady voltage
             * from 0 V to 14.4 V.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "OWN, DER AN-9";
            }
            @Rationale { text = "The resting level of G is unknown. The stock display turns itself off after 30 s with G held at 12 V (MAN p.7-36, 7-37), so a high level at rest is plausible. Current design does not comply: OI-2"; }
            subject dash : ReplacementDash;

            attribute minRestLevel : ElectricPotentialDifferenceValue = 0 [V];
            attribute maxRestLevel : ElectricPotentialDifferenceValue = 14.4 [V] { @Proposed; }
            attribute testedRestLevel : ElectricPotentialDifferenceValue;
            assume constraint restLevelInRange {
                testedRestLevel >= minRestLevel and testedRestLevel <= maxRestLevel
            }
        }
        requirement def <'PWR-9'> SupplyRange {
            doc /* The dash shall operate normally with a supply of 11.5 V to 16 V. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            @Rationale { text = "Resting battery to over-charge"; }
            subject dash : ReplacementDash;

            attribute minSupplyVoltage : ElectricPotentialDifferenceValue = 11.5 [V];
            attribute maxSupplyVoltage : ElectricPotentialDifferenceValue = 16 [V];
            attribute testedSupplyVoltage : ElectricPotentialDifferenceValue;
            attribute operatesNormally : Boolean;
            assume constraint supplyInRange {
                testedSupplyVoltage >= minSupplyVoltage and testedSupplyVoltage <= maxSupplyVoltage
            }
            require constraint normalOperation {
                operatesNormally
            }
        }
        requirement def <'PWR-10'> CrankingDip {
            doc
            /*
             * The dash shall survive a supply dip to 7 V lasting 2 s, either without resetting or by
             * recovering with no loss of stored data.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = (MethodKind::byTest, MethodKind::byAnalysis);
                phases = PhaseKind::bench;
                source = "SCH-A, SCH-BENCH";
            }
            @Rationale { text = "Engine cranking"; }
            subject dash : ReplacementDash;

            attribute dipVoltage : ElectricPotentialDifferenceValue = 7 [V];
            attribute dipDuration : DurationValue = 2 [s];
            attribute didReset : Boolean;
            attribute didRecover : Boolean;
            attribute lostStoredData : Boolean;
            require constraint survivesDip {
                not didReset or (didRecover and not lostStoredData)
            }
        }
        requirement def <'PWR-11'> ReversePolarity {
            doc
            /*
             * The dash shall draw no more than 1 mA from a reversed 12 V supply and work normally once
             * it is corrected.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-A, SCH-BENCH";
            }
            @Rationale { text = "Miswired battery. Source says 'draws nothing'; see OI-7"; }
            subject dash : ReplacementDash;

            attribute maxReverseCurrent : ElectricCurrentValue = 1 [mA] { @Proposed; }
            attribute measuredReverseCurrent : ElectricCurrentValue;
            attribute worksOnceCorrected : Boolean;
            require constraint reverseCurrentWithinLimit {
                measuredReverseCurrent <= maxReverseCurrent
            }
            require constraint undamaged {
                worksOnceCorrected
            }
        }
        requirement def <'PWR-12'> SurgeClamp {
            doc /* The dash shall have a transient suppressor (D2, P6KE20A) across its protected 12 V rail. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byInspection;
                phases = PhaseKind::bench;
                source = "SCH-A";
            }
            @Rationale { text = "Harness voltage spikes"; }
            subject dash : ReplacementDash;

            attribute suppressorPart : String = "P6KE20A";
        }
        requirement def <'PWR-13'> InputFusing {
            doc /* The dash shall be supplied through a 2 A fuse (F1). */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byInspection;
                phases = PhaseKind::bench;
                source = "SCH-A";
            }
            @Rationale { text = "Limits fault current"; }
            subject dash : ReplacementDash;

            attribute requiredFuseRating : ElectricCurrentValue = 2 [A];
            attribute installedFuseRating : ElectricCurrentValue;
            require constraint fuseRatingMatches {
                installedFuseRating == requiredFuseRating
            }
        }
        requirement def <'PWR-14'> LowBatteryShutoff {
            doc
            /*
             * The dash shall shut down early when the engine is stopped and battery voltage is below a
             * stored threshold (TBD-5).
             */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-D";
            }
            @Rationale { text = "Leaves enough charge to start"; }
            subject dash : ReplacementDash;
            frame noBatteryDrain;

            attribute lowBatteryThreshold : ElectricPotentialDifferenceValue { @ToBeDetermined { tbdId = "TBD-5"; } }
            attribute batteryVoltage : ElectricPotentialDifferenceValue;
            attribute engineIsStopped : Boolean;
            attribute shutsDownEarly : Boolean;
            require constraint shutsDownBelowThreshold {
                (engineIsStopped and batteryVoltage < lowBatteryThreshold) implies shutsDownEarly
            }
        }
        requirement def <'PWR-15'> HangRelease {
            doc /* The dash shall release HOLD within 30 s of the firmware ceasing to run normally. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "OWN, PROP";
            }
            @Rationale { text = "A hung firmware would hold the latch and drain the battery"; }
            subject dash : ReplacementDash;
            frame noBatteryDrain;

            attribute maxReleaseTime : DurationValue = 30 [s] { @Proposed; }
            attribute measuredReleaseTime : DurationValue;
            require constraint releaseTimeWithinLimit {
                measuredReleaseTime <= maxReleaseTime
            }
        }
        requirement def <'PWR-16'> ButtonWakeShutoff {
            doc
            /*
             * When woken by BTN1 with the engine not started, the dash shall switch off its 5 V rail
             * after a stored timeout (TBD-3).
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "OWN, PROP";
            }
            @Rationale { text = "A press with the engine off must not leave the dash on"; }
            subject dash : ReplacementDash;
            frame noBatteryDrain;

            attribute buttonWakeTimeout : DurationValue { @ToBeDetermined { tbdId = "TBD-3"; } }
            attribute wokenByButton : Boolean;
            attribute engineWasStarted : Boolean;
            attribute switchesOffAtTimeout : Boolean;
            require constraint buttonWakeEnds {
                (wokenByButton and not engineWasStarted) implies switchesOffAtTimeout
            }
        }

        requirement startWake : StartWake;
        requirement buttonWake : ButtonWake;
        requirement firmwareHold : FirmwareHold;
        requirement minimumWakeHold : MinimumWakeHold;
        requirement engineKeepsPower : EngineKeepsPower;
        requirement afterRideShutoff : AfterRideShutoff;
        requirement offStateCurrent : OffStateCurrent;
        requirement shutoffAnyTachLevel : ShutoffAnyTachLevel;
        requirement supplyRange : SupplyRange;
        requirement crankingDip : CrankingDip;
        requirement reversePolarity : ReversePolarity;
        requirement surgeClamp : SurgeClamp;
        requirement inputFusing : InputFusing;
        requirement lowBatteryShutoff : LowBatteryShutoff;
        requirement hangRelease : HangRelease;
        requirement buttonWakeShutoff : ButtonWakeShutoff;
    }

    package SensingRequirements {
        doc /* Section 4.2 of the specification. */

        requirement def <'SNS-1'> TachAccuracy {
            doc
            /*
             * The dash shall measure engine speed within 1 % of the simulator setting, from 1,350 rpm
             * to 9,000 rpm.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH, MAN p.3-8";
            }
            @Rationale { text = "Full range with margin. Lower bound is the manual's idle spec"; }
            subject dash : ReplacementDash;

            attribute maxRelativeError : Real = 0.01;
            attribute minEngineSpeed : FrequencyValue = 1350 [rpm];
            attribute maxEngineSpeed : FrequencyValue = 9000 [rpm];
            attribute simulatedEngineSpeed : FrequencyValue;
            attribute measuredEngineSpeed : FrequencyValue;
            assume constraint engineSpeedInRange {
                simulatedEngineSpeed >= minEngineSpeed and simulatedEngineSpeed <= maxEngineSpeed
            }
            require constraint engineSpeedWithinError {
                measuredEngineSpeed >= simulatedEngineSpeed * (1 - maxRelativeError)
                and measuredEngineSpeed <= simulatedEngineSpeed * (1 + maxRelativeError)
            }
        }
        requirement def <'SNS-2'> TachAmplitude {
            doc /* The dash shall count tach pulses with peak amplitudes from 5 V to 40 V. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = (MethodKind::byTest, MethodKind::byAnalysis);
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-B, SCH-SPRING";
            }
            @Rationale { text = "The G waveform is unknown"; }
            subject dash : ReplacementDash;

            attribute minPeakAmplitude : ElectricPotentialDifferenceValue = 5 [V];
            attribute maxPeakAmplitude : ElectricPotentialDifferenceValue = 40 [V];
            attribute testedPeakAmplitude : ElectricPotentialDifferenceValue;
            attribute appliedPulseCount : Natural;
            attribute countedPulseCount : Natural;
            assume constraint amplitudeInRange {
                testedPeakAmplitude >= minPeakAmplitude and testedPeakAmplitude <= maxPeakAmplitude
            }
            require constraint everyPulseCounted {
                countedPulseCount == appliedPulseCount
            }
        }
        requirement def <'SNS-3'> TachPulsesPerRev {
            doc /* The dash shall use a stored, adjustable value for tach pulses per crankshaft revolution. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-B, RM";
            }
            @Rationale { text = "Unknown until measured (TBD-1)"; }
            subject dash : ReplacementDash;

            attribute pulsesPerRev : Real { @ToBeDetermined { tbdId = "TBD-1"; } doc /* Stored and adjustable. */ }
        }
        requirement def <'SNS-4'> PaddleSpeed {
            doc
            /*
             * The dash shall measure paddle-wheel speed within 1 mph of the simulator setting at 5,
             * 20, 50 and 70 mph.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "Source says 'matches the simulator'"; }
            subject dash : ReplacementDash;

            attribute maxSpeedError : SpeedValue = 1 ['mi/h'] { @Proposed; }
            attribute testSpeeds : SpeedValue[4] = (5 ['mi/h'], 20 ['mi/h'], 50 ['mi/h'], 70 ['mi/h']);
            attribute simulatedSpeed : SpeedValue;
            attribute measuredSpeed : SpeedValue;
            assume constraint speedIsATestPoint {
                simulatedSpeed == testSpeeds#(1) or simulatedSpeed == testSpeeds#(2)
                or simulatedSpeed == testSpeeds#(3) or simulatedSpeed == testSpeeds#(4)
            }
            require constraint speedWithinError {
                measuredSpeed >= simulatedSpeed - maxSpeedError and measuredSpeed <= simulatedSpeed + maxSpeedError
            }
        }
        requirement def <'SNS-5'> PaddleSupply {
            doc /* The dash shall supply the paddle sensor with 10 V ±5 % at any battery voltage from 12 V to 16 V. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-B, MAN p.7-40";
            }
            @Rationale { text = "Close to the stock meter's 10.5 V"; }
            subject dash : ReplacementDash;

            attribute minBatteryVoltage : ElectricPotentialDifferenceValue = 12 [V] { @Proposed; }
            attribute maxBatteryVoltage : ElectricPotentialDifferenceValue = 16 [V] { @Proposed; }
            attribute batteryVoltage : ElectricPotentialDifferenceValue;
            attribute nominalSupplyVoltage : ElectricPotentialDifferenceValue = 10 [V];
            attribute relativeTolerance : Real = 0.05 { @Proposed; }
            attribute measuredSupplyVoltage : ElectricPotentialDifferenceValue;
            assume constraint batteryInRange {
                batteryVoltage >= minBatteryVoltage and batteryVoltage <= maxBatteryVoltage
            }
            require constraint supplyWithinTolerance {
                measuredSupplyVoltage >= nominalSupplyVoltage * (1 - relativeTolerance)
                and measuredSupplyVoltage <= nominalSupplyVoltage * (1 + relativeTolerance)
            }
        }
        requirement def <'SNS-6'> PaddleAutoCal {
            doc /* The dash shall learn the paddle speed factor from GPS during straight, steady runs. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::onSki;
                source = "SCH-B, SCH-SPRING";
            }
            @Rationale { text = "No manual calibration run"; }
            subject dash : ReplacementDash;
        }
        requirement def <'SNS-7'> GpsSpeed {
            doc /* The dash shall measure speed over ground from GPS within 2 mph of a reference at steady speed. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "GPS is the chosen speed source"; }
            subject dash : ReplacementDash;

            attribute maxSpeedError : SpeedValue = 2 ['mi/h'] { @Proposed; }
            attribute referenceSpeed : SpeedValue;
            attribute measuredSpeed : SpeedValue;
            attribute speedIsSteady : Boolean;
            assume constraint steadySpeed {
                speedIsSteady
            }
            require constraint speedWithinError {
                measuredSpeed >= referenceSpeed - maxSpeedError and measuredSpeed <= referenceSpeed + maxSpeedError
            }
        }
        requirement def <'SNS-8'> FuelLevel {
            doc
            /*
             * The dash shall convert fuel sender resistance from 0 Ω to 803 Ω into a fuel level within
             * 10 % of full of a straight line between stored empty and full points.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-D, MAN p.7-34, 7-36";
            }
            @Rationale { text = "Matches the stock sender. 0 Ω is full, see AN-3"; }
            subject dash : ReplacementDash;

            attribute minSenderResistance : ResistanceValue = 0 ['Ω'];
            attribute maxSenderResistance : ResistanceValue = 803 ['Ω'];
            attribute fullResistance : ResistanceValue { doc /* Stored calibration point, expected near 0 ohm (A-6). */ }
            attribute emptyResistance : ResistanceValue { doc /* Stored calibration point, expected near 780 ohm (AN-3). */ }
            attribute senderResistance : ResistanceValue;
            attribute indicatedLevel : Real { doc /* 0 is empty, 1 is full. */ }
            attribute expectedLevel : Real = (emptyResistance - senderResistance) / (emptyResistance - fullResistance) { @Proposed; doc /* Straight line between the stored points. */ }
            attribute maxLevelError : Real = 0.1 { @Proposed; }
            assume constraint resistanceInRange {
                senderResistance >= minSenderResistance and senderResistance <= maxSenderResistance
            }
            require constraint levelFollowsResistance {
                indicatedLevel >= expectedLevel - maxLevelError and indicatedLevel <= expectedLevel + maxLevelError
            }
        }
        requirement def <'SNS-9'> FuelSmoothing {
            doc /* The dash shall smooth the fuel reading so that the displayed level does not follow wave motion. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = (MethodKind::byTest, MethodKind::byDemonstration);
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-D";
            }
            @Rationale { text = "Slosh. Time constant TBD-7"; }
            subject dash : ReplacementDash;

            attribute smoothingTimeConstant : DurationValue { @ToBeDetermined { tbdId = "TBD-7"; } }
        }
        requirement def <'SNS-10'> OilLevelDecode {
            doc
            /*
             * The dash shall decode the oil sensor as full at 0 to 3 Ω, mid at about 100 Ω and low at
             * about 300 Ω.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "MAN p.7-33, 7-37";
            }
            @Rationale { text = "Follows the manual. Reverses the schematic: OI-1"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute maxFullResistance : ResistanceValue = 3 ['Ω'];
            attribute minMidResistance : ResistanceValue = 97 ['Ω'] { doc /* Range from AN-3 for about 100 ohm. */ }
            attribute maxMidResistance : ResistanceValue = 103 ['Ω'];
            attribute minLowResistance : ResistanceValue = 292 ['Ω'] { doc /* Range from AN-3 for about 300 ohm. */ }
            attribute maxLowResistance : ResistanceValue = 308 ['Ω'];
            attribute sensorResistance : ResistanceValue;
            attribute decodedLevel : OilLevelKind;
            require constraint fullDecoded {
                sensorResistance <= maxFullResistance implies decodedLevel == OilLevelKind::full
            }
            require constraint midDecoded {
                (sensorResistance >= minMidResistance and sensorResistance <= maxMidResistance) implies decodedLevel == OilLevelKind::mid
            }
            require constraint lowDecoded {
                (sensorResistance >= minLowResistance and sensorResistance <= maxLowResistance) implies decodedLevel == OilLevelKind::low
            }
        }
        requirement def <'SNS-11'> OilSensorOpenIsLow {
            doc /* The dash shall treat an open oil sensor circuit as low oil. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "MAN p.7-37";
            }
            @Rationale { text = "Fail-safe, and how the stock meter behaves"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute sensorIsOpen : Boolean;
            attribute readsLow : Boolean;
            require constraint openReadsLow {
                sensorIsOpen implies readsLow
            }
        }
        requirement def <'SNS-12'> BatteryVoltage {
            doc /* The dash shall measure battery voltage within 0.1 V of a multimeter at 11.5, 12.6 and 14.4 V. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            @Rationale { text = "Needs calibration, see AN-4"; }
            subject dash : ReplacementDash;

            attribute maxVoltageError : ElectricPotentialDifferenceValue = 0.1 [V];
            attribute testVoltages : ElectricPotentialDifferenceValue[3] = (11.5 [V], 12.6 [V], 14.4 [V]);
            attribute multimeterVoltage : ElectricPotentialDifferenceValue;
            attribute measuredVoltage : ElectricPotentialDifferenceValue;
            attribute isAtTestVoltage : Boolean { doc /* Supply set to one of the test voltages. */ }
            assume constraint atTestVoltage {
                isAtTestVoltage
            }
            require constraint voltageWithinError {
                measuredVoltage >= multimeterVoltage - maxVoltageError and measuredVoltage <= multimeterVoltage + maxVoltageError
            }
        }
        requirement def <'SNS-13'> WaterTemperature {
            doc
            /*
             * The dash shall measure cooling-water temperature within 3 °F in ice water and in boiling
             * water (about 211 °F).
             */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-D, SCH-BENCH";
            }
            @Rationale { text = "Added sensor, not on the stock ski"; }
            subject dash : ReplacementDash;

            attribute maxTemperatureError : TemperatureDifferenceValue = 3 ['°F'];
            attribute iceWaterError : TemperatureDifferenceValue { doc /* Size of the error in ice water (32 °F). */ }
            attribute boilingWaterError : TemperatureDifferenceValue { doc /* Size of the error in boiling water (about 211 °F). */ }
            require constraint temperatureWithinError {
                iceWaterError <= maxTemperatureError and boilingWaterError <= maxTemperatureError
            }
        }
        requirement def <'SNS-14'> WarningLineSensing {
            doc /* The dash shall detect each of the three CDI warning lines being pulled to ground. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-C, MAN p.7-38, 7-39";
            }
            @Rationale { text = "Overheat 1, overheat 2, exhaust"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute oh1IsPulledLow : Boolean;
            attribute oh2IsPulledLow : Boolean;
            attribute exhIsPulledLow : Boolean;
            attribute oh1IsDetected : Boolean;
            attribute oh2IsDetected : Boolean;
            attribute exhIsDetected : Boolean;
            require constraint eachLineDetected {
                (oh1IsPulledLow implies oh1IsDetected)
                and (oh2IsPulledLow implies oh2IsDetected)
                and (exhIsPulledLow implies exhIsDetected)
            }
        }
        requirement def <'SNS-15'> OptoIsolation {
            doc
            /*
             * The dash shall couple the tach, paddle, warning, start and BTN1 signals to the 3.3 V
             * logic only through optocouplers.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byInspection;
                phases = PhaseKind::bench;
                source = "SCH-B, C";
            }
            @Rationale { text = "Keeps harness spikes away from the ESP32. Does not cover analog inputs, OI-6"; }
            subject dash : ReplacementDash;
        }

        requirement tachAccuracy : TachAccuracy;
        requirement tachAmplitude : TachAmplitude;
        requirement tachPulsesPerRev : TachPulsesPerRev;
        requirement paddleSpeed : PaddleSpeed;
        requirement paddleSupply : PaddleSupply;
        requirement paddleAutoCal : PaddleAutoCal;
        requirement gpsSpeed : GpsSpeed;
        requirement fuelLevel : FuelLevel;
        requirement fuelSmoothing : FuelSmoothing;
        requirement oilLevelDecode : OilLevelDecode;
        requirement oilSensorOpenIsLow : OilSensorOpenIsLow;
        requirement batteryVoltage : BatteryVoltage;
        requirement waterTemperature : WaterTemperature;
        requirement warningLineSensing : WarningLineSensing;
        requirement optoIsolation : OptoIsolation;
    }

    package AlarmRequirements {
        doc /* Section 4.3 of the specification. */

        requirement def <'ALM-1'> Overheat2Alert {
            doc
            /*
             * The dash shall show a full-screen alert and sound a steady tone while tach pulses are
             * present and overheat 2 is active.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-C, MAN p.7-39";
            }
            @Rationale { text = "Most serious CDI warning; steady tone as stock"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute hasTachPulses : Boolean;
            attribute overheat2IsActive : Boolean;
            attribute showsFullScreenAlert : Boolean;
            attribute soundsSteadyTone : Boolean;
            require constraint alertsRider {
                (hasTachPulses and overheat2IsActive) implies (showsFullScreenAlert and soundsSteadyTone)
            }
        }
        requirement def <'ALM-2'> Overheat1Warning {
            doc
            /*
             * The dash shall show an icon and sound the intermittent pattern while tach pulses are
             * present and overheat 1 is active, unless overheat 2 is active (ALM-1 then applies).
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-C, MAN p.7-38";
            }
            @Rationale { text = "As stock"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute overheat1IsActive : Boolean;
            attribute hasTachPulses : Boolean;
            attribute overheat2IsActive : Boolean { doc /* Overheat 2 line low. */ }
            attribute showsIcon : Boolean;
            attribute soundsIntermittentPattern : Boolean;
            require constraint warnsRider {
                (overheat1IsActive and hasTachPulses and not (hasTachPulses and overheat2IsActive))
                implies (showsIcon and soundsIntermittentPattern)
            }
        }
        requirement def <'ALM-3'> ExhaustWarning {
            doc
            /*
             * The dash shall show an icon and sound the intermittent pattern while tach pulses are
             * present and the exhaust temperature warning is active, unless overheat 2 is active
             * (ALM-1 then applies).
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-C, MAN p.7-39";
            }
            @Rationale { text = "As stock"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute exhaustWarningIsActive : Boolean;
            attribute hasTachPulses : Boolean;
            attribute overheat2IsActive : Boolean { doc /* Overheat 2 line low. */ }
            attribute showsIcon : Boolean;
            attribute soundsIntermittentPattern : Boolean;
            require constraint warnsRider {
                (exhaustWarningIsActive and hasTachPulses and not (hasTachPulses and overheat2IsActive))
                implies (showsIcon and soundsIntermittentPattern)
            }
        }
        requirement def <'ALM-4'> LowOilWarning {
            doc
            /*
             * The dash shall show an icon and sound the intermittent pattern when the oil level is
             * low, unless overheat 2 is active (ALM-1 then applies).
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-D, MAN p.7-37";
            }
            @Rationale { text = "Oil-injected two-stroke"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute oilIsLow : Boolean;
            attribute hasTachPulses : Boolean;
            attribute overheat2IsActive : Boolean { doc /* Overheat 2 line low. */ }
            attribute showsIcon : Boolean;
            attribute soundsIntermittentPattern : Boolean;
            require constraint warnsRider {
                (oilIsLow and not (hasTachPulses and overheat2IsActive))
                implies (showsIcon and soundsIntermittentPattern)
            }
        }
        requirement def <'ALM-5'> LowFuelWarning {
            doc
            /*
             * The dash shall show an icon and sound the intermittent pattern when fuel is below a
             * stored threshold (TBD-8), unless overheat 2 is active (ALM-1 then applies).
             */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "MAN p.7-36";
            }
            @Rationale { text = "The stock meter does this; the design does not mention it"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute lowFuelThreshold : Real { @ToBeDetermined { tbdId = "TBD-8"; } doc /* Fraction of full. */ }
            attribute fuelLevel : Real;
            attribute hasTachPulses : Boolean;
            attribute overheat2IsActive : Boolean;
            attribute showsIcon : Boolean;
            attribute soundsIntermittentPattern : Boolean;
            require constraint warnsRider {
                (fuelLevel < lowFuelThreshold and not (hasTachPulses and overheat2IsActive))
                implies (showsIcon and soundsIntermittentPattern)
            }
        }
        requirement def <'ALM-6'> WarningGating {
            doc /* The dash shall ignore the CDI warning lines while no tach pulses are present. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-C, SCH-BENCH";
            }
            @Rationale { text = "An unpowered CDI may let them sit low"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute hasTachPulses : Boolean;
            attribute cdiWarningIsShown : Boolean;
            require constraint ignoredWithoutPulses {
                not hasTachPulses implies not cdiWarningIsShown
            }
        }
        requirement def <'ALM-7'> BuzzerDrive {
            doc /* The dash shall sink up to 150 mA from the stock buzzer. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = (MethodKind::byTest, MethodKind::byAnalysis);
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "SCH-SPRING, SCH-E";
            }
            @Rationale { text = "The buzzer check limit"; }
            subject dash : ReplacementDash;

            attribute requiredSinkCurrent : ElectricCurrentValue = 150 [mA];
            attribute demonstratedSinkCurrent : ElectricCurrentValue;
            require constraint sinksRequiredCurrent {
                demonstratedSinkCurrent >= requiredSinkCurrent
            }
        }

        requirement overheat2Alert : Overheat2Alert;
        requirement overheat1Warning : Overheat1Warning;
        requirement exhaustWarning : ExhaustWarning;
        requirement lowOilWarning : LowOilWarning;
        requirement lowFuelWarning : LowFuelWarning;
        requirement warningGating : WarningGating;
        requirement buzzerDrive : BuzzerDrive;
    }

    package DisplayRequirements {
        doc /* Section 4.4 of the specification. */

        requirement def <'DSP-1'> SunlightReadability {
            doc
            /*
             * The display shall let the rider read speed and rpm at arm's length, outdoors at noon at
             * full backlight, through the housing window.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "Top technical risk"; }
            subject dash : ReplacementDash;
            frame readableInSunlight;
        }
        requirement def <'DSP-2'> SpeedReadout {
            doc /* The dash shall show GPS speed in mph as the main number. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, MOCK";
            }
            @Rationale { text = "Primary use"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-3'> NoLockIndication {
            doc /* The dash shall show "--" instead of a speed while GPS has no lock. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "MOCK";
            }
            @Rationale { text = "Never show a wrong number"; }
            subject dash : ReplacementDash;

            attribute hasGpsLock : Boolean;
            attribute showsDashes : Boolean;
            require constraint dashesWithoutLock {
                not hasGpsLock implies showsDashes
            }
        }
        requirement def <'DSP-4'> PerimeterTach {
            doc /* The dash shall show engine speed as an arc around the edge of the round display. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, MOCK";
            }
            @Rationale { text = "Owner liked it"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-5'> TachColorZones {
            doc /* The dash shall change the tach color at stored amber and red thresholds (TBD-2). */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "MOCK, RM";
            }
            @Rationale { text = "Warns near the limit"; }
            subject dash : ReplacementDash;

            attribute amberThreshold : FrequencyValue { @ToBeDetermined { tbdId = "TBD-2"; } }
            attribute redThreshold : FrequencyValue { @ToBeDetermined { tbdId = "TBD-2"; } }
        }
        requirement def <'DSP-6'> FuelReadout {
            doc /* The dash shall show the fuel level. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "RM, MOCK";
            }
            @Rationale { text = "Stock function"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-7'> OilReadout {
            doc /* The dash shall show the oil state. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "RM, MOCK";
            }
            @Rationale { text = "Stock function"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-8'> BatteryReadout {
            doc /* The dash shall show battery voltage. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-D, MOCK";
            }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-9'> WaterTempReadout {
            doc /* The dash shall show water temperature in °F. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-D, MOCK";
            }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-10'> EngineHoursReadout {
            doc /* The dash shall show engine hours to 0.1 h. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "RM, MOCK";
            }
            @Rationale { text = "Stock function"; }
            subject dash : ReplacementDash;

            attribute requiredResolution : DurationValue = 0.1 [h];
            attribute displayedResolution : DurationValue;
            require constraint resolutionMet {
                displayedResolution <= requiredResolution
            }
        }
        requirement def <'DSP-11'> TripAndTopSpeed {
            doc /* The dash shall show trip distance and top speed. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "MOCK";
            }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-12'> RideSummary {
            doc /* The dash shall show a ride summary from engine stop until it turns off. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-13'> ButtonWakeScreen {
            doc
            /*
             * When woken by BTN1 with the engine off, the dash shall show fuel, engine hours and the
             * last ride's summary.
             */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-E";
            }
            @Rationale { text = "Check the ski without starting it"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DSP-14'> ScreenChange {
            doc /* The dash shall change screens when the rider presses BTN1 while it is on. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-E";
            }
            @Rationale { text = "BTN1 is also the mode button"; }
            subject dash : ReplacementDash;
        }

        requirement sunlightReadability : SunlightReadability;
        requirement speedReadout : SpeedReadout;
        requirement noLockIndication : NoLockIndication;
        requirement perimeterTach : PerimeterTach;
        requirement tachColorZones : TachColorZones;
        requirement fuelReadout : FuelReadout;
        requirement oilReadout : OilReadout;
        requirement batteryReadout : BatteryReadout;
        requirement waterTempReadout : WaterTempReadout;
        requirement engineHoursReadout : EngineHoursReadout;
        requirement tripAndTopSpeed : TripAndTopSpeed;
        requirement rideSummary : RideSummary;
        requirement buttonWakeScreen : ButtonWakeScreen;
        requirement screenChange : ScreenChange;
    }

    package DataRequirements {
        doc /* Section 4.5 of the specification. */

        requirement def <'DAT-1'> PersistTotals {
            doc
            /*
             * The dash shall retain engine hours, odometer and trip through a supply cut at any
             * moment, losing no more than the last 60 s of accumulation.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            @Rationale { text = "The latch or battery can cut power mid-ride"; }
            subject dash : ReplacementDash;

            attribute maxLostAccumulation : DurationValue = 60 [s] { @Proposed; }
            attribute lostAccumulation : DurationValue;
            require constraint lossWithinLimit {
                lostAccumulation <= maxLostAccumulation
            }
        }
        requirement def <'DAT-2'> TripReset {
            doc /* The dash shall reset the trip when the rider operates BTN2. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-E";
            }
            subject dash : ReplacementDash;
        }
        requirement def <'DAT-6'> KeepLastRide {
            doc /* The dash shall keep the last ride's summary while it is off. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "SCH-E, DER";
            }
            @Rationale { text = "DSP-13 needs it"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DAT-3'> GpxExport {
            doc /* The dash shall provide each ride as a GPX file that the rider can download to a phone or laptop. */
            @RequirementInfo {
                priority = PriorityKind::could;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "Most-wanted extra"; }
            subject dash : ReplacementDash;
        }
        requirement def <'DAT-4'> LeanAngle {
            doc /* The dash shall show lean angle from the IMU. */
            @RequirementInfo {
                priority = PriorityKind::could;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "Most-wanted extra. Accuracy TBD-10"; }
            subject dash : ReplacementDash;

            attribute leanAngleAccuracy : AngularMeasureValue { @ToBeDetermined { tbdId = "TBD-10"; } }
        }
        requirement def <'DAT-5'> GForce {
            doc /* The dash shall show g-force from the IMU. */
            @RequirementInfo {
                priority = PriorityKind::could;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, SCH-BENCH";
            }
            @Rationale { text = "Most-wanted extra. Accuracy TBD-10"; }
            subject dash : ReplacementDash;

            attribute gForceAccuracy : Real { @ToBeDetermined { tbdId = "TBD-10"; } doc /* In multiples of standard gravity. */ }
        }

        requirement persistTotals : PersistTotals;
        requirement tripReset : TripReset;
        requirement keepLastRide : KeepLastRide;
        requirement gpxExport : GpxExport;
        requirement leanAngle : LeanAngle;
        requirement gForce : GForce;
    }

    package EnvironmentRequirements {
        doc /* Section 4.6 of the specification. */

        requirement def <'ENV-1'> SprayResistance {
            doc /* The housing shall admit no water during a garden-hose spray. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            @Rationale { text = "Watercraft use. Duration not specified, TBD-11"; }
            subject dash : ReplacementDash;

            attribute sprayDuration : DurationValue { @ToBeDetermined { tbdId = "TBD-11"; } }
            attribute waterIsFoundInside : Boolean;
            require constraint staysDry {
                not waterIsFoundInside
            }
        }
        requirement def <'ENV-2'> NoFogging {
            doc /* The display window shall not fog when moved from 30 min in a freezer into a warm room. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            @Rationale { text = "Condensation"; }
            subject dash : ReplacementDash;

            attribute freezerTime : DurationValue = 30 [min];
            attribute windowFogs : Boolean;
            require constraint staysClear {
                not windowFogs
            }
        }
        requirement def <'ENV-3'> HeatInSun {
            doc /* The display shall stay readable after 1 h in direct sun. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::bench;
                source = "SCH-BENCH";
            }
            @Rationale { text = "Dark housing in summer"; }
            subject dash : ReplacementDash;
            frame readableInSunlight;

            attribute sunExposureTime : DurationValue = 1 [h];
            attribute displayIsReadable : Boolean;
            require constraint staysReadable {
                displayIsReadable
            }
        }
        requirement def <'ENV-4'> IgnitionNoise {
            doc
            /*
             * The dash shall show no false rpm readings, false warnings or resets caused by ignition
             * noise at high rpm.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byTest;
                phases = PhaseKind::onSki;
                source = "SCH-SPRING";
            }
            @Rationale { text = "Real ignition noise cannot be simulated on the bench"; }
            subject dash : ReplacementDash;
            frame trustworthyWarnings;

            attribute falseRpmReadingCount : Natural;
            attribute falseWarningCount : Natural;
            attribute noiseResetCount : Natural;
            require constraint noNoiseEffects {
                falseRpmReadingCount == 0 and falseWarningCount == 0 and noiseResetCount == 0
            }
        }

        requirement sprayResistance : SprayResistance;
        requirement noFogging : NoFogging;
        requirement heatInSun : HeatInSun;
        requirement ignitionNoise : IgnitionNoise;
    }

    package DesignConstraints {
        doc /* Section 4.7 of the specification. */

        requirement def <'CON-1'> StockConnectors {
            doc
            /*
             * The dash shall connect to the ski only through the original meter connectors, leaving
             * the ski's harness uncut.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = (MethodKind::byInspection, MethodKind::byDemonstration);
                phases = (PhaseKind::bench, PhaseKind::onSki);
                source = "RM, SCH-J1";
            }
            @Rationale { text = "Reversible"; }
            subject dash : ReplacementDash;

            attribute skiHarnessIsCut : Boolean;
            require constraint harnessLeftIntact {
                not skiHarnessIsCut
            }
        }
        requirement def <'CON-2'> PerfboardBuild {
            doc /* The interface board shall be built on perfboard with through-hole parts and ready-made modules. */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byInspection;
                phases = PhaseKind::bench;
                source = "OWN, SCH-BOM";
            }
            @Rationale { text = "No custom PCB; common parts"; }
            subject dash : ReplacementDash;
            frame commonParts;
            frame simpleTools;
        }
        requirement def <'CON-3'> BenchTestable {
            doc
            /*
             * The simulator, bench supply, a test load and direct-wired sensors shall exercise every
             * J1 signal without the ski.
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byDemonstration;
                phases = PhaseKind::bench;
                source = "OWN, SCH-G";
            }
            @Rationale { text = "Ski in storage until spring 2027"; }
            subject dash : ReplacementDash;
            frame winterBenchTesting;
        }
        requirement def <'CON-4'> SimpleTestEquipment {
            doc /* Each verification shall need no oscilloscope or logic analyzer. */
            @RequirementInfo {
                priority = PriorityKind::should;
                methods = MethodKind::byInspection;
                phases = PhaseKind::bench;
                source = "OWN";
            }
            @Rationale { text = "Owner has a multimeter"; }
            subject dash : ReplacementDash;
            frame simpleTools;
        }
        requirement def <'CON-5'> DisplayModule {
            doc
            /*
             * The dash shall use the Adafruit Qualia ESP32-S3 (#5800) with the 4" round 720x720
             * display (#5793).
             */
            @RequirementInfo {
                priority = PriorityKind::must;
                methods = MethodKind::byInspection;
                phases = PhaseKind::bench;
                source = "OWN, RM";
            }
            @Rationale { text = "Chosen hardware, not yet bought"; }
            subject dash : ReplacementDash;

            attribute boardProductNumber : String = "5800";
            attribute displayProductNumber : String = "5793";
        }

        requirement stockConnectors : StockConnectors;
        requirement perfboardBuild : PerfboardBuild;
        requirement benchTestable : BenchTestable;
        requirement simpleTestEquipment : SimpleTestEquipment;
        requirement displayModule : DisplayModule;
    }

    package RequirementIssueLinks {
        doc /* Which requirements depend on which open items, TBDs and assumptions. */

        #affectedBy dependency from startWake to 'A-1';
        #affectedBy dependency from startWake to 'A-4';
        #affectedBy dependency from startWake to 'TBD-17';
        #affectedBy dependency from buttonWake to 'OI-5';
        #affectedBy dependency from buttonWake to 'TBD-3';
        #affectedBy dependency from minimumWakeHold to 'A-7';
        #affectedBy dependency from afterRideShutoff to 'OI-2';
        #affectedBy dependency from afterRideShutoff to 'TBD-4';
        #affectedBy dependency from afterRideShutoff to 'A-5';
        #affectedBy dependency from afterRideShutoff to 'A-7';
        #affectedBy dependency from offStateCurrent to 'OI-16';
        #affectedBy dependency from offStateCurrent to 'OI-18';
        #affectedBy dependency from shutoffAnyTachLevel to 'OI-2';
        #affectedBy dependency from shutoffAnyTachLevel to 'A-7';
        #affectedBy dependency from supplyRange to 'OI-17';
        #affectedBy dependency from crankingDip to 'OI-17';
        #affectedBy dependency from reversePolarity to 'OI-7';
        #affectedBy dependency from reversePolarity to 'A-7';
        #affectedBy dependency from lowBatteryShutoff to 'TBD-5';
        #affectedBy dependency from lowBatteryShutoff to 'OI-17';
        #affectedBy dependency from hangRelease to 'A-7';
        #affectedBy dependency from buttonWakeShutoff to 'TBD-3';
        #affectedBy dependency from buttonWakeShutoff to 'A-7';
        #affectedBy dependency from tachAccuracy to 'OI-9';
        #affectedBy dependency from tachAccuracy to 'TBD-1';
        #affectedBy dependency from tachAmplitude to 'OI-3';
        #affectedBy dependency from tachAmplitude to 'OI-9';
        #affectedBy dependency from tachAmplitude to 'OI-15';
        #affectedBy dependency from tachAmplitude to 'TBD-1';
        #affectedBy dependency from tachPulsesPerRev to 'TBD-1';
        #affectedBy dependency from paddleSpeed to 'A-7';
        #affectedBy dependency from paddleSupply to 'OI-10';
        #affectedBy dependency from paddleSupply to 'A-7';
        #affectedBy dependency from paddleAutoCal to 'TBD-12';
        #affectedBy dependency from gpsSpeed to 'A-7';
        #affectedBy dependency from fuelLevel to 'OI-14';
        #affectedBy dependency from fuelLevel to 'A-6';
        #affectedBy dependency from fuelLevel to 'A-7';
        #affectedBy dependency from fuelSmoothing to 'TBD-7';
        #affectedBy dependency from oilLevelDecode to 'OI-1';
        #affectedBy dependency from batteryVoltage to 'OI-4';
        #affectedBy dependency from waterTemperature to 'A-3';
        #affectedBy dependency from warningLineSensing to 'A-2';
        #affectedBy dependency from optoIsolation to 'OI-6';
        #affectedBy dependency from overheat2Alert to 'A-3';
        #affectedBy dependency from overheat1Warning to 'TBD-6';
        #affectedBy dependency from exhaustWarning to 'TBD-6';
        #affectedBy dependency from lowOilWarning to 'OI-1';
        #affectedBy dependency from lowOilWarning to 'TBD-6';
        #affectedBy dependency from lowFuelWarning to 'TBD-6';
        #affectedBy dependency from lowFuelWarning to 'TBD-8';
        #affectedBy dependency from warningGating to 'TBD-4';
        #affectedBy dependency from warningGating to 'A-2';
        #affectedBy dependency from buzzerDrive to 'OI-8';
        #affectedBy dependency from sunlightReadability to 'TBD-15';
        #affectedBy dependency from noLockIndication to 'TBD-13';
        #affectedBy dependency from perimeterTach to 'OI-11';
        #affectedBy dependency from tachColorZones to 'TBD-2';
        #affectedBy dependency from fuelReadout to 'OI-14';
        #affectedBy dependency from waterTempReadout to 'TBD-14';
        #affectedBy dependency from rideSummary to 'TBD-17';
        #affectedBy dependency from rideSummary to 'A-4';
        #affectedBy dependency from persistTotals to 'A-7';
        #affectedBy dependency from tripReset to 'OI-5';
        #affectedBy dependency from gpxExport to 'TBD-9';
        #affectedBy dependency from leanAngle to 'TBD-10';
        #affectedBy dependency from gForce to 'TBD-10';
        #affectedBy dependency from sprayResistance to 'TBD-11';
        #affectedBy dependency from sprayResistance to 'TBD-15';
        #affectedBy dependency from noFogging to 'TBD-15';
        #affectedBy dependency from heatInSun to 'TBD-15';
        #affectedBy dependency from stockConnectors to 'TBD-16';
        #affectedBy dependency from displayModule to 'OI-13';
    }
}
