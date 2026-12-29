package DashInterfaces {
    doc /* Port and interface definitions (spec sections 5.6 and 5.8).
         * Directions are written from the dash's side. The ski, rider and simulator
         * use the conjugated ports (~). */

    private import DashItems::*;

    // ---- Dash boundary ports ------------------------------------------------

    port def SkiPowerPort {
        doc /* Constant 12 V and ground, J1-1 and J1-2. Live with the ski off (A-1). */
        in item batteryPower : ElectricPower;
        inout item groundReturn : ElectricPower {
            doc /* J1-2. Added to the contract so that power and ground stay separate nets. */
        }
    }

    port def StartSensePort {
        doc /* Start wire, J1-3. 12 V while the start button is held. */
        in item startSignal : SwitchedVoltage;
    }

    port def TachPort {
        doc /* Tach line from the CDI, J1-4. Waveform and resting level unknown (TBD-1, OI-2). */
        in item tachPulses : PulseSignal;
    }

    port def WarningPort {
        doc /* CDI warning lines, J1-5 to J1-7. */
        in item oh1Signal : WarningSignal;
        in item oh2Signal : WarningSignal;
        in item exhSignal : WarningSignal;
    }

    port def PaddlePort {
        doc /* Paddle-wheel sensor, J1-8 (10 V supply out) and J1-9 (pulses in). */
        out item paddleSupply : ElectricPower;
        in item paddlePulses : PulseSignal;
        inout item groundReturn : ElectricPower { doc /* B wire, joined to J1-2 in the adapter harness. */ }
    }

    port def FuelPort {
        doc /* Fuel sender, J1-10. 0 ohm is taken as full (A-6). */
        in item fuelResistance : ResistanceSignal;
        inout item groundReturn : ElectricPower { doc /* B wire, joined to J1-2 in the adapter harness. */ }
    }

    port def OilPort {
        doc /* Oil level sensor, J1-11. 0 ohm is full, 300 ohm is low (SNS-10). */
        in item oilResistance : ResistanceSignal;
        inout item groundReturn : ElectricPower { doc /* B wire, joined to J1-2 in the adapter harness. */ }
    }

    port def BuzzerPort {
        doc /* Buzzer low side, J1-12. Active means pulled to ground. */
        out item buzzerDrive : SwitchedVoltage;
    }

    port def ButtonPort {
        doc /* Rider's presses on the two buttons, wired through J2. */
        in item modePress : ButtonPress;
        in item tripPress : ButtonPress;
    }

    port def RiderDisplayPort {
        doc /* What the display shows the rider. */
        out item displayedInfo : DisplayedInfo;
    }

    port def GnssPort {
        doc /* Satellite signals into the GPS antenna. */
        in item gnssSignal : GnssSignal;
    }

    port def RideDataPort {
        doc /* Ride file download. The transport is TBD-9. */
        out item gpxFile : GpxFile;
    }

    // ---- Internal ports -----------------------------------------------------

    port def Power5VPort {
        doc /* Power section to Qualia. */
        out item supply5V : ElectricPower;
        inout item groundReturn : ElectricPower;
    }

    port def HoldPort {
        doc /* Qualia to power section. High keeps the dash on. */
        out item holdCommand : LogicSignal;
    }

    port def LogicPulsePort {
        doc /* Pulse section to Qualia: cleaned 3.3 V pulses. */
        out item tachLogic : PulseSignal;
        out item paddleLogic : PulseSignal;
    }

    port def BuzzerCommandPort {
        doc /* Qualia to buzzer section. High sounds the buzzer. */
        out item buzzerCommand : LogicSignal;
    }

    port def I2cPort {
        doc /* Qualia's STEMMA QT port to each I2C device, with the 3.3 V supply. */
        inout item i2cData : I2cData;
        out item supply3V3 : ElectricPower;
        inout item groundReturn : ElectricPower;
    }

    port def SwitchedPowerPort {
        doc /* Power section to the other board sections: V12SW, live only while on. */
        out item supply12VSwitched : ElectricPower;
    }

    port def DisplayDataPort {
        doc /* Qualia to round display. */
        out item pixelData : PixelData;
    }

    port def ProbePort {
        doc /* Water probe to analog section, through J3. */
        out item probeResistance : ResistanceSignal;
        inout item groundReturn : ElectricPower;
    }

    port def SoundPort {
        doc /* Buzzer to rider. Added to the contract to carry WarningSound (5.7). */
        out item warningSound : WarningSound;
    }

    port def PressPort {
        doc /* The face of one button. Added to split ButtonPort between BTN1 and BTN2. */
        in item press : ButtonPress;
    }

    // ---- Interfaces between the dash and its surroundings -------------------

    interface def PowerInterface {
        end port skiSide : ~SkiPowerPort;
        end port dashSide : SkiPowerPort;
        flow batteryFlow of ElectricPower from skiSide.batteryPower to dashSide.batteryPower;
    }

    interface def StartInterface {
        end port skiSide : ~StartSensePort;
        end port dashSide : StartSensePort;
        flow startFlow of SwitchedVoltage from skiSide.startSignal to dashSide.startSignal;
    }

    interface def TachInterface {
        end port skiSide : ~TachPort;
        end port dashSide : TachPort;
        flow tachFlow of PulseSignal from skiSide.tachPulses to dashSide.tachPulses;
    }

    interface def WarningInterface {
        end port skiSide : ~WarningPort;
        end port dashSide : WarningPort;
        flow oh1Flow of WarningSignal from skiSide.oh1Signal to dashSide.oh1Signal;
        flow oh2Flow of WarningSignal from skiSide.oh2Signal to dashSide.oh2Signal;
        flow exhFlow of WarningSignal from skiSide.exhSignal to dashSide.exhSignal;
    }

    interface def PaddleInterface {
        end port skiSide : ~PaddlePort;
        end port dashSide : PaddlePort;
        flow supplyFlow of ElectricPower from dashSide.paddleSupply to skiSide.paddleSupply;
        flow pulseFlow of PulseSignal from skiSide.paddlePulses to dashSide.paddlePulses;
    }

    interface def FuelInterface {
        end port skiSide : ~FuelPort;
        end port dashSide : FuelPort;
        flow fuelFlow of ResistanceSignal from skiSide.fuelResistance to dashSide.fuelResistance;
    }

    interface def OilInterface {
        end port skiSide : ~OilPort;
        end port dashSide : OilPort;
        flow oilFlow of ResistanceSignal from skiSide.oilResistance to dashSide.oilResistance;
    }

    interface def BuzzerInterface {
        end port dashSide : BuzzerPort;
        end port skiSide : ~BuzzerPort;
        flow buzzerFlow of SwitchedVoltage from dashSide.buzzerDrive to skiSide.buzzerDrive;
    }

    interface def GnssInterface {
        end port satelliteSide : ~GnssPort;
        end port dashSide : GnssPort;
        flow gnssFlow of GnssSignal from satelliteSide.gnssSignal to dashSide.gnssSignal;
    }

    abstract interface def RiderInterface {
        doc /* Between dash and rider. The display and the buttons use different ports, so
             * each link has its own specialization below. */
        end port dashSide;
        end port riderSide;
    }

    interface def RiderDisplayInterface :> RiderInterface {
        end port dashSide : RiderDisplayPort :>> RiderInterface::dashSide;
        end port riderSide : ~RiderDisplayPort :>> RiderInterface::riderSide;
        flow infoFlow of DisplayedInfo from dashSide.displayedInfo to riderSide.displayedInfo;
    }

    interface def RiderButtonInterface :> RiderInterface {
        end port dashSide : ButtonPort :>> RiderInterface::dashSide;
        end port riderSide : ~ButtonPort :>> RiderInterface::riderSide;
        flow modeFlow of ButtonPress from riderSide.modePress to dashSide.modePress;
        flow tripFlow of ButtonPress from riderSide.tripPress to dashSide.tripPress;
    }

    interface def RideDataInterface {
        end port dashSide : RideDataPort;
        end port deviceSide : ~RideDataPort;
        flow gpxFlow of GpxFile from dashSide.gpxFile to deviceSide.gpxFile;
    }

    interface def SoundInterface {
        doc /* Buzzer sound to the rider's ears. Added to the contract. */
        end port buzzerSide : SoundPort;
        end port riderSide : ~SoundPort;
        flow soundFlow of WarningSound from buzzerSide.warningSound to riderSide.warningSound;
    }

    // ---- Interfaces inside the dash (added; 5.8 lists only external ones) ---

    interface def Power5VInterface {
        end port supplySide : Power5VPort;
        end port loadSide : ~Power5VPort;
        flow supply5VFlow of ElectricPower from supplySide.supply5V to loadSide.supply5V;
    }

    interface def HoldInterface {
        end port controllerSide : HoldPort;
        end port latchSide : ~HoldPort;
        flow holdFlow of LogicSignal from controllerSide.holdCommand to latchSide.holdCommand;
    }

    interface def LogicPulseInterface {
        end port boardSide : LogicPulsePort;
        end port controllerSide : ~LogicPulsePort;
        flow tachLogicFlow of PulseSignal from boardSide.tachLogic to controllerSide.tachLogic;
        flow paddleLogicFlow of PulseSignal from boardSide.paddleLogic to controllerSide.paddleLogic;
    }

    interface def BuzzerCommandInterface {
        end port controllerSide : BuzzerCommandPort;
        end port driverSide : ~BuzzerCommandPort;
        flow commandFlow of LogicSignal from controllerSide.buzzerCommand to driverSide.buzzerCommand;
    }

    interface def I2cInterface {
        end port controllerSide : I2cPort;
        end port deviceSide : ~I2cPort;
        flow commandFlow of I2cData from controllerSide.i2cData to deviceSide.i2cData;
        flow replyFlow of I2cData from deviceSide.i2cData to controllerSide.i2cData;
        flow supply3V3Flow of ElectricPower from controllerSide.supply3V3 to deviceSide.supply3V3;
    }

    interface def SwitchedPowerInterface {
        end port supplySide : SwitchedPowerPort;
        end port loadSide : ~SwitchedPowerPort;
        flow switchedFlow of ElectricPower
            from supplySide.supply12VSwitched to loadSide.supply12VSwitched;
    }

    interface def DisplayDataInterface {
        end port controllerSide : DisplayDataPort;
        end port displaySide : ~DisplayDataPort;
        flow pixelFlow of PixelData from controllerSide.pixelData to displaySide.pixelData;
    }

    interface def ProbeInterface {
        end port probeSide : ProbePort;
        end port boardSide : ~ProbePort;
        flow probeFlow of ResistanceSignal from probeSide.probeResistance to boardSide.probeResistance;
    }
}
