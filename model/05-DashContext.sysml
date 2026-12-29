package DashContext {
    doc /* Everything outside the dash: the ski, rider, satellites, phone, and the bench
         * simulator that stands in for the ski (spec 5.3, 5.5, 5.8).
         * Two contexts use the same dash and the same interface definitions. */

    private import ScalarValues::*;
    private import DashUnits::*;
    private import USCustomaryUnits::mph;
    private import ModelingMetadata::Issue;
    private import DashItems::*;
    private import DashInterfaces::*;
    private import DashParts::*;

    // =========================================================================
    // The ski
    // =========================================================================

    part def SkiBattery {
        attribute nominalVoltage : ElectricPotentialDifferenceValue = 12 [V];
        attribute capacity : ElectricChargeValue = 19 [A*h];
        port powerOut : ~SkiPowerPort;
    }

    part def SkiMeterFuse {
        doc /* The ski's own fuse for the meter circuit. */
        attribute ratedCurrent : ElectricCurrentValue = 10 [A];
        port batteryEnd : SkiPowerPort;
        port meterEnd : ~SkiPowerPort;
    }

    part def LanyardSwitch {
        attribute isAttached : Boolean;
    }

    part def StartSwitch {
        doc /* Puts 12 V on Ch while held, but only with the lanyard attached. */
        attribute isHeld : Boolean;
        attribute isLanyardAttached : Boolean;
        port startOut : ~StartSensePort;
        assert constraint startWireLive {
            startOut.startSignal.isActive == (isHeld and isLanyardAttached)
        }
    }

    part def CdiUnit {
        doc /* Ignition unit. Tach waveform, amplitude and resting level are unknown (TBD-1,
             * OI-2). Warning lines are assumed to float when inactive (A-2). */
        attribute idleSpeed : FrequencyValue = 1350 [min^-1] { doc /* Manual's idle spec. */ }
        port tachOut : ~TachPort;
        port warningOut : ~WarningPort;
    }

    part def PaddleSensor {
        attribute pulsesPerTurn : Positive = 2;
        port paddleOut : ~PaddlePort;
    }

    part def FuelSender {
        doc /* Switched resistor ladder, so the resistance changes in steps (OI-14). */
        attribute fullResistance : ResistanceValue default 0 ['Ω'] {
            doc /* Inferred from the manual, to be confirmed on the ski. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "A-6"; }
        }
        attribute emptyResistance : ResistanceValue default 780 ['Ω'] {
            doc /* About this value; 757 to 803 ohm. */
            @ValueStatus { kind = ValueStatusKind::nominal; specRef = "AN-3"; }
        }
        port fuelOut : ~FuelPort;
    }

    part def OilLevelSensor {
        doc /* Two floats give three levels. Values follow the manual (SNS-10), which is the
             * reverse of the schematic (OI-1). */
        attribute fullResistance : ResistanceValue default 0 ['Ω'] {
            @ValueStatus { kind = ValueStatusKind::nominal; specRef = "SNS-10"; }
        }
        attribute midResistance : ResistanceValue default 100 ['Ω'] {
            @ValueStatus { kind = ValueStatusKind::nominal; specRef = "SNS-10"; }
        }
        attribute lowResistance : ResistanceValue default 300 ['Ω'] {
            @ValueStatus { kind = ValueStatusKind::nominal; specRef = "SNS-10"; }
        }
        port oilOut : ~OilPort;
    }

    part def StockBuzzer {
        attribute maxCurrent : ElectricCurrentValue default 150 [mA] {
            doc /* Pass limit of the buzzer check, not a measured draw. */
            @ValueStatus { kind = ValueStatusKind::limit; specRef = "ALM-7, VS-5"; }
        }
        port plus : Terminal { doc /* L/R lead, joined to 12 V in the adapter harness. */ }
        port buzzerIn : ~BuzzerPort;
        port sound : SoundPort;
    }

    part def Ski {
        doc /* 2001 Yamaha GP1200R: only the parts that the dash connects to. */
        part battery : SkiBattery;
        part meterFuse : SkiMeterFuse;
        part cdiUnit : CdiUnit;
        part startSwitch : StartSwitch;
        part lanyardSwitch : LanyardSwitch;
        part paddleSensor : PaddleSensor;
        part fuelSender : FuelSender;
        part oilLevelSensor : OilLevelSensor;
        part stockBuzzer : StockBuzzer;

        interface fuseFeed : PowerInterface
            connect skiSide ::> battery.powerOut to dashSide ::> meterFuse.batteryEnd;
        bind meterFuse.batteryEnd.batteryPower = meterFuse.meterEnd.batteryPower {
            doc /* The fuse passes battery power through. */
        }
        bind meterFuse.batteryEnd.groundReturn = meterFuse.meterEnd.groundReturn;
        bind startSwitch.isLanyardAttached = lanyardSwitch.isAttached;
    }

    // =========================================================================
    // People, satellites and devices
    // =========================================================================

    part def Rider {
        port eyes : ~RiderDisplayPort;
        port hands : ~ButtonPort;
        port ears : ~SoundPort;
    }

    part def GpsConstellation {
        port gnssOut : ~GnssPort;
    }

    part def PhoneLaptop {
        doc /* Receives ride files. The transfer method is TBD-9. */
        port rideDataIn : ~RideDataPort;
    }

    // =========================================================================
    // Ski simulator, schematic sheet G
    // =========================================================================

    action def SimScenario {
        doc /* A scripted run of rpm, speed, warnings and start presses. */
        attribute runTime : DurationValue;
    }

    part def SimFirmware {
        doc /* Compiles, but has never run on hardware. */
        attribute pulsesPerRev : Real default 3.0 {
            @ValueStatus { kind = ValueStatusKind::placeholder; specRef = "TBD-1"; }
        }
        attribute paddlePulseRatePerMph : FrequencyValue default 2 [Hz] {
            doc /* Pulse rate at 1 mph. */
            @ValueStatus { kind = ValueStatusKind::placeholder; specRef = "TBD-12"; }
        }
        attribute rpmJitterFraction : Real default 0.008 { doc /* Turn off for SNS-1 tests. */ }
        attribute loopGap : DurationValue default 90 [s] { doc /* Pause between looped scenarios. */ }

        perform action ride : SimScenario {
            doc /* Start, idle, 52 mph cruise, lanyard off. */
            attribute :>> runTime = 76 [s];
        }
        perform action alarms : SimScenario {
            doc /* Each warning in turn at idle. */
            attribute :>> runTime = 47 [s];
        }
        perform action sweep : SimScenario {
            doc /* Up to 9,000 rpm and 70 mph and back. */
            attribute :>> runTime = 73 [s];
        }
        perform action stall : SimScenario {
            doc /* Engine dies while the ski coasts. */
            attribute :>> runTime = 27 [s];
        }
    }

    part def SimController {
        doc /* ESP32 DevKitC, powered and controlled over USB. */
        port gpio25 : Terminal { doc /* TACH */ }
        port gpio26 : Terminal { doc /* SPD */ }
        port gpio27 : Terminal { doc /* OH1 */ }
        port gpio32 : Terminal { doc /* OH2 */ }
        port gpio33 : Terminal { doc /* EXH */ }
        port gpio13 : Terminal { doc /* START */ }
        port v5 : Terminal;
        port gnd : Terminal;
        part simFirmware : SimFirmware;
    }

    part def DarlingtonArray :> ElectronicPart {
        doc /* Each output pulls its line to ground, as the CDI and an open-collector sensor do. */
        port in1 : Terminal;
        port in2 : Terminal;
        port in3 : Terminal;
        port in4 : Terminal;
        port in5 : Terminal;
        port in6 : Terminal;
        port out1 : Terminal;
        port out2 : Terminal;
        port out3 : Terminal;
        port out4 : Terminal;
        port out5 : Terminal;
        port out6 : Terminal;
        port com : Terminal { doc /* Clamps the relay coil's spike to 12 V. */ }
        port gnd : Terminal;
    }

    part def StartRelay :> ElectronicPart {
        port coilPlus : Terminal;
        port coilMinus : Terminal;
        port contactIn : Terminal;
        port contactOut : Terminal { doc /* Normally open. */ }
    }

    part def PushButton :> ElectronicPart {
        port contactA : Terminal;
        port contactB : Terminal;
    }

    part def FuelPot :> ElectronicPart {
        attribute maxResistance : ResistanceValue = 1 ['kΩ'];
        port line : Terminal;
        port ground : Terminal;
    }

    part def OilSelector :> ElectronicPart {
        doc /* Three positions. Resistances and meanings follow SNS-10. */
        @Issue { text = "OI-1: the drawn labels call 300 ohm full and 0 ohm low. Relabel before bench testing."; }
        attribute fullResistance : ResistanceValue = 0 ['Ω'];
        attribute midResistance : ResistanceValue = 100 ['Ω'];
        attribute lowResistance : ResistanceValue = 300 ['Ω'];
        port line : Terminal;
        port ground : Terminal;
    }

    part def TachLevelJumper :> ElectronicPart {
        port v12 : Terminal;
        port v5 : Terminal;
        port selected : Terminal { doc /* Joined to v12 or v5 by the jumper. */ }
    }

    part def SimBuzzer :> ElectronicPart {
        doc /* 12 V piezo with an LED and 2.2 kohm resistor beside it. */
        port plus : Terminal;
        port minus : Terminal;
        port sound : SoundPort;
    }

    part def SkiSimulator {
        doc /* Enabling system for bench tests. Plugs into J1 in place of the ski; never installed. */
        @Issue { text = "OI-2: with the engine stopped the tach output rests high through R1, which holds the dash's wake latch on."; }

        // Same ski-side ports as the ski's parts
        port startOut : ~StartSensePort;
        port tachOut : ~TachPort;
        port warningOut : ~WarningPort;
        port paddleOut : ~PaddlePort;
        port fuelOut : ~FuelPort;
        port oilOut : ~OilPort;
        port buzzerIn : ~BuzzerPort;
        // Its own supply, from the bench supply
        port supplyIn : SkiPowerPort;

        port v12 : Terminal;
        port ground : Terminal;

        part harnessPlug : HarnessConnector { doc /* Mates with the dash's J1. */ }
        part simController : SimController;
        part simDriver : DarlingtonArray { :>> refDes = "U1"; :>> partNumber = "ULN2003A"; }
        part startRelay : StartRelay { :>> refDes = "K1"; }
        part manualStartButton : PushButton { :>> refDes = "SW1"; }
        part fuelPot : FuelPot { :>> refDes = "VR1"; }
        part oilSelector : OilSelector { :>> refDes = "SW2"; }
        part tachLevelJumper : TachLevelJumper { :>> refDes = "JP1"; }
        part tachPullup : Resistor {
            doc /* Supporting part: on sheet G but not in the 5.5 table. */
            :>> refDes = "R1"; :>> resistance = 1 ['kΩ'];
        }
        part simBuzzer : SimBuzzer { :>> refDes = "BZ1"; }

        connect supplyIn.batteryPower to v12;
        connect supplyIn.groundReturn to ground;

        connect simController.gpio25 to simDriver.in1;
        connect simController.gpio26 to simDriver.in2;
        connect simController.gpio27 to simDriver.in3;
        connect simController.gpio32 to simDriver.in4;
        connect simController.gpio33 to simDriver.in5;
        connect simController.gpio13 to simDriver.in6;

        // Tach, with its selectable pull-up
        connect simDriver.out1 to tachOut;
        connect v12 to tachLevelJumper.v12;
        connect simController.v5 to tachLevelJumper.v5;
        connect tachLevelJumper.selected to tachPullup.a;
        connect tachPullup.b to tachOut;

        // Paddle (pulled up by the dash) and warnings
        connect simDriver.out2 to paddleOut.paddlePulses;
        connect simDriver.out3 to warningOut.oh1Signal;
        connect simDriver.out4 to warningOut.oh2Signal;
        connect simDriver.out5 to warningOut.exhSignal;

        // Start: relay and manual button in parallel
        connect v12 to startRelay.coilPlus;
        connect startRelay.coilMinus to simDriver.out6;
        connect v12 to startRelay.contactIn;
        connect startRelay.contactOut to startOut;
        connect v12 to manualStartButton.contactA;
        connect manualStartButton.contactB to startOut;

        // Senders and buzzer
        connect fuelPot.line to fuelOut.fuelResistance;
        connect fuelPot.ground to ground;
        connect oilSelector.line to oilOut.oilResistance;
        connect oilSelector.ground to ground;
        connect v12 to simBuzzer.plus;
        connect simBuzzer.minus to buzzerIn;

        connect v12 to simDriver.com;
        connect simDriver.gnd to ground;
        connect simController.gnd to ground;
    }

    part def BenchSupply {
        doc /* Adjustable and current limited. Cannot reach the 40 V tach limit (OI-15). */
        attribute minVoltage : ElectricPotentialDifferenceValue = 0 [V];
        attribute maxVoltage : ElectricPotentialDifferenceValue = 30 [V];
        attribute setVoltage : ElectricPotentialDifferenceValue { doc /* Chosen for each test. */ }
        attribute currentLimit : ElectricCurrentValue { doc /* Chosen for each test. */ }
        port powerOut : ~SkiPowerPort;
    }

    // =========================================================================
    // Contexts
    // =========================================================================

    abstract part def DashContextBase {
        doc /* What both contexts share: the dash, rider, satellites and phone, and their links. */
        part dash : ReplacementDash;
        part rider : Rider;
        part gpsSatellites : GpsConstellation;
        part phoneLaptop : PhoneLaptop;

        interface gnssLink : GnssInterface
            connect satelliteSide ::> gpsSatellites.gnssOut to dashSide ::> dash.gnssInput;
        interface riderDisplayLink : RiderDisplayInterface
            connect dashSide ::> dash.riderDisplay to riderSide ::> rider.eyes;
        interface riderButtonLink : RiderButtonInterface
            connect dashSide ::> dash.riderButtons to riderSide ::> rider.hands;
        interface rideDataLink : RideDataInterface
            connect dashSide ::> dash.rideData to deviceSide ::> phoneLaptop.rideDataIn;
    }

    part def OperationalContext :> DashContextBase {
        doc /* The dash installed on the ski. */
        part ski : Ski;

        interface batteryLink : PowerInterface
            connect skiSide ::> ski.meterFuse.meterEnd to dashSide ::> dash.skiPower;
        interface startLink : StartInterface
            connect skiSide ::> ski.startSwitch.startOut to dashSide ::> dash.startSense;
        interface tachLink : TachInterface
            connect skiSide ::> ski.cdiUnit.tachOut to dashSide ::> dash.tachInput;
        interface warningLink : WarningInterface
            connect skiSide ::> ski.cdiUnit.warningOut to dashSide ::> dash.warningInput;
        interface paddleLink : PaddleInterface
            connect skiSide ::> ski.paddleSensor.paddleOut to dashSide ::> dash.paddleInput;
        interface fuelLink : FuelInterface
            connect skiSide ::> ski.fuelSender.fuelOut to dashSide ::> dash.fuelInput;
        interface oilLink : OilInterface
            connect skiSide ::> ski.oilLevelSensor.oilOut to dashSide ::> dash.oilInput;
        interface buzzerLink : BuzzerInterface
            connect dashSide ::> dash.buzzerOutput to skiSide ::> ski.stockBuzzer.buzzerIn;

        // The buzzer's + lead takes 12 V inside the adapter harness
        connect dash.adapterHarness.buzzerPlus to ski.stockBuzzer.plus;
        interface soundLink : SoundInterface
            connect buzzerSide ::> ski.stockBuzzer.sound to riderSide ::> rider.ears;
    }

    part def BenchContext :> DashContextBase {
        doc /* Bench testing, with the simulator at J1. The probe and buttons are the dash's
             * own and plug into J3 and J2. The links below use the dash's boundary ports, as on
             * the ski. Physically harnessPlug goes straight into J1 and adapterHarness is not
             * fitted, so bench tests do not exercise the adapter harness. */
        part skiSimulator : SkiSimulator;
        part benchSupply : BenchSupply;

        interface batteryLink : PowerInterface
            connect skiSide ::> benchSupply.powerOut to dashSide ::> dash.skiPower;
        interface simulatorSupplyLink : PowerInterface
            connect skiSide ::> benchSupply.powerOut to dashSide ::> skiSimulator.supplyIn {
            doc /* Second load on the supply. Measure off current at J1-1 only, without it. */
        }
        interface startLink : StartInterface
            connect skiSide ::> skiSimulator.startOut to dashSide ::> dash.startSense;
        interface tachLink : TachInterface
            connect skiSide ::> skiSimulator.tachOut to dashSide ::> dash.tachInput;
        interface warningLink : WarningInterface
            connect skiSide ::> skiSimulator.warningOut to dashSide ::> dash.warningInput;
        interface paddleLink : PaddleInterface
            connect skiSide ::> skiSimulator.paddleOut to dashSide ::> dash.paddleInput;
        interface fuelLink : FuelInterface
            connect skiSide ::> skiSimulator.fuelOut to dashSide ::> dash.fuelInput;
        interface oilLink : OilInterface
            connect skiSide ::> skiSimulator.oilOut to dashSide ::> dash.oilInput;
        interface buzzerLink : BuzzerInterface
            connect dashSide ::> dash.buzzerOutput to skiSide ::> skiSimulator.buzzerIn;
        interface soundLink : SoundInterface
            connect buzzerSide ::> skiSimulator.simBuzzer.sound to riderSide ::> rider.ears;
    }

    part operationalContext : OperationalContext;
    part benchContext : BenchContext;
}
