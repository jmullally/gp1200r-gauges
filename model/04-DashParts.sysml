package DashParts {
    doc /* The replacement dash and its parts (spec 5.4), wired as drawn on schematic sheets
         * A to F. The interface board, firmware and housing are planned, not built.
         *
         * Parts marked "Supporting part" are on the schematic but not in the 5.4 table. They
         * are here so that the circuit connections are complete. */

    private import ScalarValues::*;
    private import DashUnits::*;
    private import USCustomaryUnits::mph;
    private import ModelingMetadata::Issue;
    private import DashItems::*;
    private import DashInterfaces::*;
    private import DashBehavior::*;

    // =========================================================================
    // Electrical building blocks
    // =========================================================================

    port def Terminal {
        doc /* One electrical terminal or a net's junction point. Terminals connected
             * together are the same net. */
        inout item net : ElectricPower;
    }

    abstract part def ElectronicPart {
        attribute refDes : String [0..1] { doc /* Reference designator on the schematic. */ }
        attribute partNumber : String [0..1];
    }

    part def InputFuse :> ElectronicPart {
        attribute ratedCurrent : ElectricCurrentValue;
        port supplyEnd : Terminal;
        port loadEnd : Terminal;
    }

    part def Resistor :> ElectronicPart {
        attribute resistance : ResistanceValue;
        attribute tolerance : Real [0..1] { doc /* Fraction, for example 0.01 for 1 %. */ }
        attribute powerRating : PowerValue default 0.25 [W];
        port a : Terminal;
        port b : Terminal;
    }

    part def Capacitor :> ElectronicPart {
        attribute capacitance : CapacitanceValue;
        attribute ratedVoltage : ElectricPotentialDifferenceValue [0..1];
        port positive : Terminal;
        port negative : Terminal;
    }

    abstract part def Diode :> ElectronicPart {
        port anode : Terminal;
        port cathode : Terminal;
    }

    part def SchottkyDiode :> Diode {
        attribute forwardDrop : ElectricPotentialDifferenceValue;
    }
    part def SignalDiode :> Diode {
        attribute :>> partNumber = "1N4148";
    }
    part def TransientSuppressor :> Diode;
    part def ZenerDiode :> Diode {
        attribute zenerVoltage : ElectricPotentialDifferenceValue;
    }

    part def PChannelMosfet :> ElectronicPart {
        attribute maxGateThreshold : ElectricPotentialDifferenceValue { doc /* Magnitude. */ }
        port gate : Terminal;
        port drain : Terminal;
        port source : Terminal;
    }

    part def NChannelMosfet :> ElectronicPart {
        attribute minGateThreshold : ElectricPotentialDifferenceValue;
        attribute typicalGateThreshold : ElectricPotentialDifferenceValue;
        attribute maxGateThreshold : ElectricPotentialDifferenceValue;
        port gate : Terminal;
        port drain : Terminal;
        port source : Terminal;
    }

    part def NpnTransistor :> ElectronicPart {
        port base : Terminal;
        port collector : Terminal;
        port emitter : Terminal;
    }

    part def StepDownRegulator :> ElectronicPart {
        attribute outputVoltage : ElectricPotentialDifferenceValue;
        attribute maxOutputCurrent : ElectricCurrentValue;
        attribute minInputVoltage : ElectricPotentialDifferenceValue;
        port vin : Terminal;
        port vout : Terminal;
        port gnd : Terminal;
    }

    part def LinearRegulator :> ElectronicPart {
        attribute outputVoltage : ElectricPotentialDifferenceValue;
        port vin : Terminal;
        port vout : Terminal;
        port gnd : Terminal;
    }

    enum def OptoInputKind {
        enum pulse { doc /* Tach and paddle. */ }
        enum typeL { doc /* LED fed from V12SW; the line pulls it on by going low. */ }
        enum typeH { doc /* LED fed by the line; 12 V on the line turns it on. */ }
    }

    part def Optocoupler :> ElectronicPart {
        doc /* The only signal path is light from the LED to the transistor. Ground is
             * still shared across the board (OI-6). */
        attribute :>> partNumber = "PC817";
        attribute inputKind : OptoInputKind;
        port ledAnode : Terminal;
        port ledCathode : Terminal;
        port collector : Terminal;
        port emitter : Terminal;
    }

    part def SchmittInverter :> ElectronicPart {
        doc /* Two of the six gates are used. Inputs 5, 9, 11 and 13 are tied to ground. */
        port in1 : Terminal;
        port out1 : Terminal;
        port in2 : Terminal;
        port out2 : Terminal;
        port vcc : Terminal;
        port gnd : Terminal;
    }

    part def VoltageDivider :> ElectronicPart {
        attribute topResistance : ResistanceValue;
        attribute bottomResistance : ResistanceValue;
        attribute tolerance : Real;
        attribute divisionRatio : Real = (topResistance + bottomResistance) / bottomResistance;
        port top : Terminal;
        port tap : Terminal;
        port bottom : Terminal;
    }

    part def AnalogConverter :> ElectronicPart {
        attribute i2cAddress : Natural;
        attribute i2cAddressHex : String;
        attribute fullScale : ElectricPotentialDifferenceValue { doc /* Range is plus or minus this. */ }
        port addr : Terminal { doc /* Tied to ground for 0x48. */ }
        port ain0 : Terminal { doc /* Fuel sender. 0 V full, 1.47 V empty expected. */ }
        port ain1 : Terminal { doc /* Oil. 0 V full, 0.30 V mid, 0.76 V low, 3.3 V open expected. */ }
        port ain2 : Terminal { doc /* V12SW divided by 5.7. */ }
        port ain3 : Terminal { doc /* Water probe. 1.65 V at 25 deg C, 0.37 V at 80 deg C expected. */ }
        port vdd : Terminal;
        port gnd : Terminal;
        port i2c : ~I2cPort;
    }

    part def IoExpander :> ElectronicPart {
        doc /* All inputs are active low: a low pin means the signal is present. */
        attribute i2cAddress : Natural;
        attribute i2cAddressHex : String;
        port a0 : Terminal { doc /* a0 to a2 tied to ground for 0x20. */ }
        port a1 : Terminal;
        port a2 : Terminal;
        port gp0 : Terminal { doc /* OH1, Gy/B. */ }
        port gp1 : Terminal { doc /* OH2, Gy/R. */ }
        port gp2 : Terminal { doc /* EXH, Gy/Y. */ }
        port gp3 : Terminal { doc /* START, Ch. */ }
        port gp4 : Terminal { doc /* BTN1. */ }
        port gp5 : Terminal { doc /* BTN2. */ }
        port gp6 : Terminal { doc /* Spare, internal pull-up on. */ }
        port gp7 : Terminal { doc /* Spare, internal pull-up on. */ }
        port reset : Terminal;
        port vdd : Terminal;
        port gnd : Terminal;
        port i2c : ~I2cPort;
    }

    // =========================================================================
    // Connectors and pin maps
    // =========================================================================

    part def ConnectorPin {
        attribute number : Positive;
        attribute net : String;
        attribute skiWire : String [0..1] { doc /* Wire color and connector, meter side. */ }
        attribute carries : String;
    }

    part def HarnessConnector {
        doc /* J1, Deutsch DT 12-pin. Spec table 6.1. */
        attribute refDes : String = "J1";
        part pin1 : ConnectorPin {
            :>> number = 1; :>> net = "+12V";
            :>> skiWire = "R, 6-pin natural; buzzer L/R joined here";
            :>> carries = "Constant battery through the ski's 10 A fuse";
        }
        part pin2 : ConnectorPin {
            :>> number = 2; :>> net = "GND";
            :>> skiWire = "B, 6-pin natural; B from speed, fuel and oil joined here";
            :>> carries = "Single star ground";
        }
        part pin3 : ConnectorPin {
            :>> number = 3; :>> net = "CH";
            :>> skiWire = "Ch, single-pin";
            :>> carries = "12 V while start is held";
        }
        part pin4 : ConnectorPin {
            :>> number = 4; :>> net = "TACH";
            :>> skiWire = "G, 6-pin natural";
            :>> carries = "Tach pulses from the CDI";
        }
        part pin5 : ConnectorPin {
            :>> number = 5; :>> net = "OH1";
            :>> skiWire = "Gy/B, 6-pin natural";
            :>> carries = "Overheat 1, pulled low when active";
        }
        part pin6 : ConnectorPin {
            :>> number = 6; :>> net = "OH2";
            :>> skiWire = "Gy/R, 6-pin natural";
            :>> carries = "Overheat 2, pulled low when active";
        }
        part pin7 : ConnectorPin {
            :>> number = 7; :>> net = "EXH";
            :>> skiWire = "Gy/Y, 6-pin natural";
            :>> carries = "Exhaust temperature, pulled low when active";
        }
        part pin8 : ConnectorPin {
            :>> number = 8; :>> net = "SPD+";
            :>> skiWire = "R/W, white 3-pin";
            :>> carries = "10 V out to the paddle sensor";
        }
        part pin9 : ConnectorPin {
            :>> number = 9; :>> net = "SPD";
            :>> skiWire = "Y, white 3-pin";
            :>> carries = "Square wave, 2 pulses per turn";
        }
        part pin10 : ConnectorPin {
            :>> number = 10; :>> net = "FUEL";
            :>> skiWire = "W/L, green 2-pin";
            :>> carries = "Fuel sender, 0 to 800 ohm to ground";
        }
        part pin11 : ConnectorPin {
            :>> number = 11; :>> net = "OIL";
            :>> skiWire = "L, white 2-pin";
            :>> carries = "Oil sensor, 0 ohm full, 100 ohm mid or 300 ohm low, to ground";
        }
        part pin12 : ConnectorPin {
            :>> number = 12; :>> net = "BUZ-";
            :>> skiWire = "L/B, buzzer lead";
            :>> carries = "Buzzer low side, switched by Q4";
        }
    }

    enum def ContactKind {
        enum pin;
        enum socket;
    }

    part def MeterConnector {
        doc /* One of the six connectors on the stock meter's harness; Sumitomo MT .090 sealed.
             * Part numbers come from comparing photos, not from markings on the housing. */
        attribute housingColor : String;
        attribute ways : Positive;
        attribute housingPartNumber : String [0..1] { doc /* Meter side, the half this harness needs. */ }
        attribute matingPartNumber : String [0..1] { doc /* Ski side. */ }
        attribute contact : ContactKind [0..1] { doc /* Contacts in the meter-side half. */ }
        attribute wires : String[1..*] { doc /* Colors only. Cavity positions are not known (TBD-16). */ }
    }

    part def ButtonConnector {
        doc /* J2. Two buttons need four conductors. */
        attribute refDes : String = "J2";
        port v12p : Terminal { doc /* Feeds BTN1. */ }
        port btn1 : Terminal { doc /* BTN1 signal, 12 V when pressed. */ }
        port btn2 : Terminal { doc /* BTN2 signal, low when pressed. */ }
        port gnd : Terminal { doc /* BTN2 return. */ }
    }

    part def ProbeConnector {
        doc /* J3, to the water-temperature probe. */
        attribute refDes : String = "J3";
        port probe : Terminal;
        port gnd : Terminal;
    }

    enum def PinUseKind {
        enum input;
        enum output;
        enum bidirectional;
        enum power;
        enum spare;
    }

    part def ControllerPin {
        attribute pinName : String;
        attribute net : String;
        attribute pinUse : PinUseKind;
        attribute note : String [0..1];
    }

    // =========================================================================
    // Sheet A: power and auto-on latch
    // =========================================================================

    part def WakeInput {
        doc /* Supporting part: the resistor and diode feed into WAKE used by the start wire and BTN1. */
        port signal : Terminal;
        port wake : Terminal;
        part seriesResistor : Resistor { :>> resistance = 10 ['kΩ']; }
        part blockingDiode : SignalDiode;
        connect signal to seriesResistor.a;
        connect seriesResistor.b to blockingDiode.anode;
        connect blockingDiode.cathode to wake;
    }

    part def TachWakeInput {
        doc /* Supporting part: charge pump from the tach line into WAKE. Pulses pass a little charge
             * each; a steady level passes none, so the dash can switch off (PWR-8, AN-9). */
        port signal : Terminal;
        port wake : Terminal;
        port ground : Terminal;
        port pumpNode : Terminal;
        part seriesResistor : Resistor { :>> resistance = 10 ['kΩ']; }
        part couplingCapacitor : Capacitor {
            doc /* Film or X7R ceramic. Not polarized, so either way round. */
            :>> refDes = "C7"; :>> capacitance = 0.1E-6 [F]; :>> ratedVoltage = 100 [V];
        }
        part resetDiode : SignalDiode {
            doc /* Resets C7 on each falling edge. */
            :>> refDes = "D9";
        }
        part blockingDiode : SignalDiode;
        connect signal to seriesResistor.a;
        connect seriesResistor.b to couplingCapacitor.positive;
        connect couplingCapacitor.negative to pumpNode;
        connect resetDiode.anode to ground;
        connect resetDiode.cathode to pumpNode;
        connect pumpNode to blockingDiode.anode;
        connect blockingDiode.cathode to wake;
    }

    part def PowerSection {
        doc /* Protection, wake latch and 5 V supply. Q1 is on while either Q2 (WAKE) or
             * Q3 (HOLD) pulls its gate down. */
        @Issue { text = "OI-19: weak tach pulses may not hold the latch on without HOLD."; }

        // Section boundary
        port skiPower : SkiPowerPort;
        port startSense : StartSensePort;
        port tachInput : TachPort;
        port hold : ~HoldPort;
        port supply5V : Power5VPort;
        port switchedPower : SwitchedPowerPort;
        port btn1 : Terminal;

        // Nets
        port v12p : Terminal { doc /* Protected 12 V, always on. */ }
        port v12sw : Terminal { doc /* 12 V only while the dash is on. */ }
        port gateNode : Terminal;
        port pullDownNode : Terminal { doc /* Joins the Q2 drain and Q3 collector. */ }
        port wakeNode : Terminal { doc /* WAKE. */ }
        port ground : Terminal;

        // Protection
        part inputFuse : InputFuse {
            :>> refDes = "F1";
            :>> ratedCurrent = 2 [A];
        }
        part reverseDiode : SchottkyDiode {
            :>> refDes = "D1"; :>> partNumber = "1N5822";
            :>> forwardDrop = 0.4 [V] {
                @ValueStatus { kind = ValueStatusKind::assumption; specRef = "Section 7"; }
            }
        }
        part surgeClamp : TransientSuppressor {
            :>> refDes = "D2"; :>> partNumber = "P6KE20A";
        }
        part bulkCapacitor : Capacitor {
            :>> refDes = "C1"; :>> capacitance = 100E-6 [F]; :>> ratedVoltage = 35 [V];
        }

        // Main switch
        part gateClamp : ZenerDiode {
            :>> refDes = "D3"; :>> partNumber = "1N4744A"; :>> zenerVoltage = 15 [V];
        }
        part powerSwitch : PChannelMosfet {
            :>> refDes = "Q1"; :>> partNumber = "IRF9Z34N"; :>> maxGateThreshold = 4 [V];
        }
        part gatePullup : Resistor {
            doc /* Supporting part. Holds Q1 off. */
            :>> refDes = "R1"; :>> resistance = 100 ['kΩ'];
        }
        part gateResistor : Resistor {
            doc /* Supporting part. */
            :>> refDes = "R2"; :>> resistance = 10 ['kΩ'];
        }

        // Wake latch
        part wakeSwitch : NChannelMosfet {
            :>> refDes = "Q2"; :>> partNumber = "2N7000";
            :>> minGateThreshold = 0.8 [V] {
                @ValueStatus { kind = ValueStatusKind::datasheet; specRef = "AN-1"; }
            }
            :>> typicalGateThreshold = 2.1 [V] {
                @ValueStatus { kind = ValueStatusKind::datasheet; specRef = "AN-1"; }
            }
            :>> maxGateThreshold = 3.0 [V] {
                @ValueStatus { kind = ValueStatusKind::datasheet; specRef = "AN-1"; }
            }
        }
        part wakeCapacitor : Capacitor {
            :>> refDes = "C2"; :>> capacitance = 4.7E-6 [F]; :>> ratedVoltage = 25 [V];
        }
        part wakeBleed : Resistor {
            :>> refDes = "R3"; :>> resistance = 1000 ['kΩ'];
        }
        part wakeClamp : ZenerDiode {
            :>> refDes = "D5"; :>> partNumber = "1N4742A"; :>> zenerVoltage = 12 [V];
        }
        part startWake : WakeInput { doc /* From Ch, J1-3. */ }
        part tachWake : TachWakeInput { doc /* From G, J1-4. Keeps power on while the engine runs. */ }
        part buttonWake : WakeInput { doc /* From BTN1. */ }

        // Hold path
        part holdSwitch : NpnTransistor {
            :>> refDes = "Q3"; :>> partNumber = "2N3904";
        }
        part holdBaseResistor : Resistor {
            doc /* Supporting part. */
            :>> refDes = "R5"; :>> resistance = 10 ['kΩ'];
        }
        part holdPulldown : Resistor {
            doc /* Supporting part. Holds HOLD low until the firmware drives it. */
            :>> refDes = "R6"; :>> resistance = 100 ['kΩ'];
        }

        // 5 V supply
        part regulator5V : StepDownRegulator {
            :>> refDes = "U1"; :>> partNumber = "Pololu D36V28F5";
            :>> outputVoltage = 5 [V]; :>> maxOutputCurrent = 3.2 [A];
            :>> minInputVoltage = 6 [V] {
                doc /* Stated as about 6 V. */
                @ValueStatus { kind = ValueStatusKind::nominal; specRef = "AN-8"; }
            }
        }

        // Power path: battery, F1, D1, V12P, Q1, V12SW, U1, 5 V
        connect skiPower.batteryPower to inputFuse.supplyEnd;
        connect inputFuse.loadEnd to reverseDiode.anode;
        connect reverseDiode.cathode to v12p;
        connect v12p to powerSwitch.source;
        connect powerSwitch.drain to v12sw;
        connect v12sw to regulator5V.vin;
        connect regulator5V.vout to supply5V;
        connect v12sw to switchedPower;

        // V12P clamp and bulk storage
        connect v12p to surgeClamp.cathode;
        connect surgeClamp.anode to ground;
        connect v12p to bulkCapacitor.positive;
        connect bulkCapacitor.negative to ground;

        // Q1 gate network
        connect v12p to gateClamp.cathode;
        connect gateClamp.anode to gateNode;
        connect v12p to gatePullup.a;
        connect gatePullup.b to gateNode;
        connect gateNode to powerSwitch.gate;
        connect gateNode to gateResistor.a;
        connect gateResistor.b to pullDownNode;

        // WAKE pulls the gate down through Q2
        connect startSense to startWake.signal;
        connect tachInput to tachWake.signal;
        connect btn1 to buttonWake.signal;
        connect startWake.wake to wakeNode;
        connect tachWake.wake to wakeNode;
        connect tachWake.ground to ground;
        connect buttonWake.wake to wakeNode;
        connect wakeNode to wakeClamp.cathode;
        connect wakeClamp.anode to ground;
        connect wakeNode to wakeCapacitor.positive;
        connect wakeCapacitor.negative to ground;
        connect wakeNode to wakeBleed.a;
        connect wakeBleed.b to ground;
        connect wakeNode to wakeSwitch.gate;
        connect wakeSwitch.drain to pullDownNode;
        connect wakeSwitch.source to ground;

        // HOLD pulls the gate down through Q3
        connect hold to holdPulldown.a;
        connect holdPulldown.b to ground;
        connect hold to holdBaseResistor.a;
        connect holdBaseResistor.b to holdSwitch.base;
        connect holdSwitch.collector to pullDownNode;
        connect holdSwitch.emitter to ground;

        connect regulator5V.gnd to ground;
    }

    // =========================================================================
    // Sheet B: tach and paddle wheel
    // =========================================================================

    part def PulseInputSection {
        doc /* Isolates and squares up the tach and paddle pulses. */

        port tachInput : TachPort;
        port paddleInput : PaddlePort;
        port switchedPower : ~SwitchedPowerPort;
        port logicPulses : LogicPulsePort;
        port v3v3 : Terminal;
        port ground : Terminal;

        port v10 : Terminal { doc /* 10 V sensor supply. */ }
        port tachLedNode : Terminal;
        port tachSense : Terminal;
        port paddleLine : Terminal;
        port paddleLedNode : Terminal;
        port paddleSense : Terminal;

        // Tach
        part tachResistor : Resistor {
            :>> refDes = "R7"; :>> resistance = 2.2 ['kΩ']; :>> powerRating = 1 [W];
        }
        part tachOpto : Optocoupler { :>> refDes = "U2"; :>> inputKind = OptoInputKind::pulse; }
        part tachLedDiode : SignalDiode {
            doc /* Supporting part. Protects the LED if the tach line goes negative. */
            :>> refDes = "D6";
        }
        part tachPullup : Resistor {
            doc /* Supporting part. */
            :>> refDes = "R8"; :>> resistance = 4.7 ['kΩ'];
        }
        part tachFilter : Capacitor {
            doc /* Supporting part. */
            :>> refDes = "C3"; :>> capacitance = 1E-9 [F];
        }

        // Paddle wheel
        part sensorSupply : LinearRegulator {
            @Issue { text = "OI-10: needs about 2 V of headroom, so the output sags with the battery under about 12.4 V."; }
            :>> refDes = "U4"; :>> partNumber = "78L10"; :>> outputVoltage = 10 [V];
        }
        part supplyInputCapacitor : Capacitor {
            doc /* Supporting part. */
            :>> refDes = "C4"; :>> capacitance = 0.33E-6 [F];
        }
        part supplyOutputCapacitor : Capacitor {
            doc /* Supporting part. */
            :>> refDes = "C5"; :>> capacitance = 0.1E-6 [F];
        }
        part paddleLinePullup : Resistor {
            doc /* Supporting part. Lets an open-collector sensor work. */
            :>> refDes = "R9"; :>> resistance = 2.2 ['kΩ'];
        }
        part paddleResistor : Resistor {
            doc /* Supporting part. */
            :>> refDes = "R10"; :>> resistance = 1 ['kΩ'];
        }
        part paddleOpto : Optocoupler { :>> refDes = "U3"; :>> inputKind = OptoInputKind::pulse; }
        part paddleLedDiode : SignalDiode {
            doc /* Supporting part. */
            :>> refDes = "D7";
        }
        part paddlePullup : Resistor {
            doc /* Supporting part. */
            :>> refDes = "R11"; :>> resistance = 4.7 ['kΩ'];
        }
        part paddleFilter : Capacitor {
            doc /* Supporting part. */
            :>> refDes = "C6"; :>> capacitance = 1E-9 [F];
        }

        part pulseShaper : SchmittInverter { :>> refDes = "U5"; :>> partNumber = "74HC14"; }

        part shaperDecoupling : Capacitor {
            doc /* Supporting part, across U5 pins 14 and 7. */
            :>> capacitance = 100E-9 [F];
        }

        // Tach path
        connect tachInput to tachResistor.a;
        connect tachResistor.b to tachLedNode;
        connect tachLedNode to tachOpto.ledAnode;
        connect tachLedNode to tachLedDiode.cathode;
        connect tachLedDiode.anode to ground;
        connect tachOpto.ledCathode to ground;
        connect tachOpto.collector to tachSense;
        connect tachOpto.emitter to ground;
        connect v3v3 to tachPullup.a;
        connect tachPullup.b to tachSense;
        connect tachSense to tachFilter.positive;
        connect tachFilter.negative to ground;
        connect tachSense to pulseShaper.in1;
        connect pulseShaper.out1 to logicPulses.tachLogic;

        // Sensor supply
        connect switchedPower to sensorSupply.vin;
        connect sensorSupply.vin to supplyInputCapacitor.positive;
        connect supplyInputCapacitor.negative to ground;
        connect sensorSupply.gnd to ground;
        connect sensorSupply.vout to v10;
        connect v10 to supplyOutputCapacitor.positive;
        connect supplyOutputCapacitor.negative to ground;
        connect v10 to paddleInput.paddleSupply;

        // Paddle path
        connect paddleInput.paddlePulses to paddleLine;
        connect v10 to paddleLinePullup.a;
        connect paddleLinePullup.b to paddleLine;
        connect paddleLine to paddleResistor.a;
        connect paddleResistor.b to paddleLedNode;
        connect paddleLedNode to paddleOpto.ledAnode;
        connect paddleLedNode to paddleLedDiode.cathode;
        connect paddleLedDiode.anode to ground;
        connect paddleOpto.ledCathode to ground;
        connect paddleOpto.collector to paddleSense;
        connect paddleOpto.emitter to ground;
        connect v3v3 to paddlePullup.a;
        connect paddlePullup.b to paddleSense;
        connect paddleSense to paddleFilter.positive;
        connect paddleFilter.negative to ground;
        connect paddleSense to pulseShaper.in2;
        connect pulseShaper.out2 to logicPulses.paddleLogic;

        connect v3v3 to pulseShaper.vcc;
        connect v3v3 to shaperDecoupling.positive;
        connect shaperDecoupling.negative to ground;
        connect pulseShaper.gnd to ground;
    }

    // =========================================================================
    // Sheet C: warning lines and switches
    // =========================================================================

    part def OptoSupport {
        doc /* Supporting part: the resistor, diode and pull-up around each sheet C optocoupler. */
        part seriesResistor : Resistor { :>> resistance = 4.7 ['kΩ']; }
        part ledDiode : SignalDiode;
        part pullup : Resistor { :>> resistance = 10 ['kΩ']; }
    }

    part def SwitchInputSection {
        doc /* Three Type L inputs for the CDI lines and two Type H inputs for 12 V switches,
             * all read by the expander. BTN2 goes to the expander directly. */

        port warningInput : WarningPort;
        port startSense : StartSensePort;
        port switchedPower : ~SwitchedPowerPort;
        port btn1 : Terminal;
        port btn2 : Terminal;
        port v3v3 : Terminal;
        port ground : Terminal;

        part oh1Opto : Optocoupler { :>> inputKind = OptoInputKind::typeL; }
        part oh2Opto : Optocoupler { :>> inputKind = OptoInputKind::typeL; }
        part exhOpto : Optocoupler { :>> inputKind = OptoInputKind::typeL; }
        part startOpto : Optocoupler { :>> inputKind = OptoInputKind::typeH; }
        part modeButtonOpto : Optocoupler { :>> inputKind = OptoInputKind::typeH; }

        part oh1Support : OptoSupport;
        part oh2Support : OptoSupport;
        part exhSupport : OptoSupport;
        part startSupport : OptoSupport;
        part modeButtonSupport : OptoSupport;

        part ioExpander : IoExpander {
            :>> refDes = "U7"; :>> partNumber = "MCP23008";
            :>> i2cAddress = 32; :>> i2cAddressHex = "0x20";
        }
        part resetPullup : Resistor {
            doc /* Supporting part. */
            :>> resistance = 10 ['kΩ'];
        }
        part tripPullup : Resistor {
            doc /* Supporting part. Pulls BTN2 up to 3V3. */
            :>> resistance = 10 ['kΩ'];
        }
        part tripDebounce : Capacitor {
            doc /* Supporting part. */
            :>> capacitance = 100E-9 [F];
        }

        part expanderDecoupling : Capacitor {
            doc /* Supporting part, across U7 pins 18 and 9. */
            :>> capacitance = 100E-9 [F];
        }
        connect v3v3 to expanderDecoupling.positive;
        connect expanderDecoupling.negative to ground;
        connect ioExpander.a0 to ground;
        connect ioExpander.a1 to ground;
        connect ioExpander.a2 to ground;

        // Overheat 1, Type L
        connect switchedPower to oh1Support.seriesResistor.a;
        connect oh1Support.seriesResistor.b to oh1Opto.ledAnode;
        connect oh1Support.ledDiode.cathode to oh1Opto.ledAnode;
        connect oh1Support.ledDiode.anode to oh1Opto.ledCathode;
        connect oh1Opto.ledCathode to warningInput.oh1Signal;
        connect v3v3 to oh1Support.pullup.a;
        connect oh1Support.pullup.b to oh1Opto.collector;
        connect oh1Opto.emitter to ground;
        connect oh1Opto.collector to ioExpander.gp0;

        // Overheat 2, Type L
        connect switchedPower to oh2Support.seriesResistor.a;
        connect oh2Support.seriesResistor.b to oh2Opto.ledAnode;
        connect oh2Support.ledDiode.cathode to oh2Opto.ledAnode;
        connect oh2Support.ledDiode.anode to oh2Opto.ledCathode;
        connect oh2Opto.ledCathode to warningInput.oh2Signal;
        connect v3v3 to oh2Support.pullup.a;
        connect oh2Support.pullup.b to oh2Opto.collector;
        connect oh2Opto.emitter to ground;
        connect oh2Opto.collector to ioExpander.gp1;

        // Exhaust temperature, Type L
        connect switchedPower to exhSupport.seriesResistor.a;
        connect exhSupport.seriesResistor.b to exhOpto.ledAnode;
        connect exhSupport.ledDiode.cathode to exhOpto.ledAnode;
        connect exhSupport.ledDiode.anode to exhOpto.ledCathode;
        connect exhOpto.ledCathode to warningInput.exhSignal;
        connect v3v3 to exhSupport.pullup.a;
        connect exhSupport.pullup.b to exhOpto.collector;
        connect exhOpto.emitter to ground;
        connect exhOpto.collector to ioExpander.gp2;

        // Start wire, Type H
        connect startSense to startSupport.seriesResistor.a;
        connect startSupport.seriesResistor.b to startOpto.ledAnode;
        connect startSupport.ledDiode.cathode to startOpto.ledAnode;
        connect startSupport.ledDiode.anode to ground;
        connect startOpto.ledCathode to ground;
        connect v3v3 to startSupport.pullup.a;
        connect startSupport.pullup.b to startOpto.collector;
        connect startOpto.emitter to ground;
        connect startOpto.collector to ioExpander.gp3;

        // BTN1, Type H
        connect btn1 to modeButtonSupport.seriesResistor.a;
        connect modeButtonSupport.seriesResistor.b to modeButtonOpto.ledAnode;
        connect modeButtonSupport.ledDiode.cathode to modeButtonOpto.ledAnode;
        connect modeButtonSupport.ledDiode.anode to ground;
        connect modeButtonOpto.ledCathode to ground;
        connect v3v3 to modeButtonSupport.pullup.a;
        connect modeButtonSupport.pullup.b to modeButtonOpto.collector;
        connect modeButtonOpto.emitter to ground;
        connect modeButtonOpto.collector to ioExpander.gp4;

        // BTN2, straight to the expander
        connect v3v3 to tripPullup.a;
        connect tripPullup.b to btn2;
        connect btn2 to tripDebounce.positive;
        connect tripDebounce.negative to ground;
        connect btn2 to ioExpander.gp5;

        connect v3v3 to ioExpander.vdd;
        connect v3v3 to resetPullup.a;
        connect resetPullup.b to ioExpander.reset;
        connect ioExpander.gnd to ground;
    }

    // =========================================================================
    // Sheet D: fuel, oil, battery and water temperature
    // =========================================================================

    part def ChannelFilter {
        doc /* Supporting part: 1 kohm in series and 100 nF to ground on each ADC channel. */
        port sense : Terminal;
        port adcSide : Terminal;
        port ground : Terminal;
        part seriesResistor : Resistor { :>> resistance = 1 ['kΩ']; }
        part filterCapacitor : Capacitor { :>> capacitance = 100E-9 [F]; }
        connect sense to seriesResistor.a;
        connect seriesResistor.b to adcSide;
        connect adcSide to filterCapacitor.positive;
        connect filterCapacitor.negative to ground;
    }

    part def AnalogInputSection {
        doc /* Fuel, oil, battery and water temperature into the ADC. */
        @Issue { text = "OI-6: these inputs are not isolated. Harness spikes can reach the 3.3 V side here."; }

        port fuelInput : FuelPort;
        port oilInput : OilPort;
        port probeInput : ~ProbePort;
        port switchedPower : ~SwitchedPowerPort;
        port v3v3 : Terminal;
        port ground : Terminal;

        part adc : AnalogConverter {
            :>> refDes = "U6"; :>> partNumber = "ADS1115, Adafruit #1085";
            :>> i2cAddress = 72; :>> i2cAddressHex = "0x48";
            :>> fullScale = 4.096 [V];
        }
        part batteryDivider : VoltageDivider {
            @Issue { text = "OI-4: taps V12SW after D1 and Q1, so it reads about 0.4 V low until calibrated."; }
            :>> topResistance = 47 ['kΩ']; :>> bottomResistance = 10 ['kΩ']; :>> tolerance = 0.01;
        }
        part fuelPullup : Resistor { :>> resistance = 1 ['kΩ']; :>> tolerance = 0.01; }
        part oilPullup : Resistor { :>> resistance = 1 ['kΩ']; :>> tolerance = 0.01; }
        part tempPullup : Resistor { :>> resistance = 10 ['kΩ']; :>> tolerance = 0.01; }
        part fuelFilter : ChannelFilter;
        part oilFilter : ChannelFilter;
        part batteryFilter : ChannelFilter;
        part tempFilter : ChannelFilter;

        connect adc.addr to ground;
        connect probeInput.groundReturn to ground;

        // ain0: fuel sender
        connect v3v3 to fuelPullup.a;
        connect fuelPullup.b to fuelInput.fuelResistance;
        connect fuelInput.fuelResistance to fuelFilter.sense;
        connect fuelFilter.adcSide to adc.ain0;

        // ain1: oil sensor
        connect v3v3 to oilPullup.a;
        connect oilPullup.b to oilInput.oilResistance;
        connect oilInput.oilResistance to oilFilter.sense;
        connect oilFilter.adcSide to adc.ain1;

        // ain2: battery, after D1 and Q1
        connect switchedPower to batteryDivider.top;
        connect batteryDivider.tap to batteryFilter.sense;
        connect batteryDivider.bottom to ground;
        connect batteryFilter.adcSide to adc.ain2;

        // ain3: water probe
        connect v3v3 to tempPullup.a;
        connect tempPullup.b to probeInput.probeResistance;
        connect probeInput.probeResistance to tempFilter.sense;
        connect tempFilter.adcSide to adc.ain3;

        connect fuelFilter.ground to ground;
        connect oilFilter.ground to ground;
        connect batteryFilter.ground to ground;
        connect tempFilter.ground to ground;
        connect v3v3 to adc.vdd;
        connect adc.gnd to ground;
    }

    // =========================================================================
    // Sheet E: buzzer driver
    // =========================================================================

    part def BuzzerSection {
        doc /* Q4 switches the buzzer's low side. Its high side is joined to J1-1 in the harness. */
        @Issue { text = "OI-8: base drive is about 2.6 mA, marginal for 150 mA (AN-10)."; }
        @Issue { text = "OI-7: the buzzer path bypasses F1 and D1, so reversed leads can drive a small current through Q4."; }

        port buzzerOutput : BuzzerPort;
        port buzzerCommand : ~BuzzerCommandPort;
        port v12p : Terminal;
        port ground : Terminal;

        part buzzerSwitch : NpnTransistor { :>> refDes = "Q4"; :>> partNumber = "PN2222A"; }
        part buzzerFlyback : SignalDiode { :>> refDes = "D8"; }
        part baseResistor : Resistor {
            doc /* Supporting part. */
            :>> resistance = 1 ['kΩ'];
        }
        part basePulldown : Resistor {
            doc /* Supporting part. */
            :>> resistance = 100 ['kΩ'];
        }

        connect buzzerCommand to baseResistor.a;
        connect baseResistor.b to buzzerSwitch.base;
        connect buzzerSwitch.base to basePulldown.a;
        connect basePulldown.b to ground;
        connect buzzerSwitch.emitter to ground;
        connect buzzerSwitch.collector to buzzerOutput;
        connect buzzerOutput to buzzerFlyback.anode;
        connect buzzerFlyback.cathode to v12p;
    }

    // =========================================================================
    // Interface board
    // =========================================================================

    part def InterfaceBoard {
        doc /* Perfboard, through-hole parts and ready-made modules (CON-2). Not built. */
        attribute boardWidth : LengthValue = 70 [mm] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "5.4"; }
        }
        attribute boardLength : LengthValue = 90 [mm] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "5.4"; }
        }

        // Ski side, J1
        port skiPower : SkiPowerPort;
        port startSense : StartSensePort;
        port tachInput : TachPort;
        port warningInput : WarningPort;
        port paddleInput : PaddlePort;
        port fuelInput : FuelPort;
        port oilInput : OilPort;
        port buzzerOutput : BuzzerPort;
        // Probe, J3
        port probeInput : ~ProbePort;
        // Qualia side
        port supply5V : Power5VPort;
        port hold : ~HoldPort;
        port logicPulses : LogicPulsePort;
        port buzzerCommand : ~BuzzerCommandPort;
        port v3v3 : Terminal { doc /* 3.3 V from the Qualia's STEMMA QT port. */ }
        port ground : Terminal { doc /* Star ground at J1-2. */ }

        part j1 : HarnessConnector;
        part j2 : ButtonConnector;
        part j3 : ProbeConnector;

        part powerSection : PowerSection;
        part pulseSection : PulseInputSection;
        part switchSection : SwitchInputSection;
        part analogSection : AnalogInputSection;
        part buzzerSection : BuzzerSection;
        part modeButtonPulldown : Resistor {
            doc /* Supporting part, sheet E. Holds the BTN1 line low until pressed. */
            :>> resistance = 10 ['kΩ'];
        }

        // Boundary ports are the sections' own ports. The start and tach lines each reach
        // two sections: the latch and an optocoupler.
        bind skiPower = powerSection.skiPower;
        bind startSense = powerSection.startSense;
        bind startSense = switchSection.startSense;
        bind tachInput = powerSection.tachInput;
        bind tachInput = pulseSection.tachInput;
        bind warningInput = switchSection.warningInput;
        bind paddleInput = pulseSection.paddleInput;
        bind fuelInput = analogSection.fuelInput;
        bind oilInput = analogSection.oilInput;
        bind buzzerOutput = buzzerSection.buzzerOutput;
        bind probeInput = analogSection.probeInput;
        bind supply5V = powerSection.supply5V;
        bind hold = powerSection.hold;
        bind logicPulses = pulseSection.logicPulses;
        bind buzzerCommand = buzzerSection.buzzerCommand;

        // V12SW distribution
        interface switchedToPulse : SwitchedPowerInterface
            connect supplySide ::> powerSection.switchedPower to loadSide ::> pulseSection.switchedPower;
        interface switchedToSwitch : SwitchedPowerInterface
            connect supplySide ::> powerSection.switchedPower to loadSide ::> switchSection.switchedPower;
        interface switchedToAnalog : SwitchedPowerInterface
            connect supplySide ::> powerSection.switchedPower to loadSide ::> analogSection.switchedPower;

        // V12P to the buzzer clamp and BTN1
        connect powerSection.v12p to buzzerSection.v12p;
        connect powerSection.v12p to j2.v12p;

        // Buttons
        connect j2.btn1 to powerSection.btn1;
        connect j2.btn1 to switchSection.btn1;
        connect j2.btn1 to modeButtonPulldown.a;
        connect modeButtonPulldown.b to ground;
        connect j2.btn2 to switchSection.btn2;
        connect j2.gnd to ground;

        // Probe
        connect j3.probe to probeInput.probeResistance;
        connect j3.gnd to ground;

        // 3V3 and star ground
        connect v3v3 to pulseSection.v3v3;
        connect v3v3 to switchSection.v3v3;
        connect v3v3 to analogSection.v3v3;
        connect skiPower.groundReturn to ground;
        connect supply5V.groundReturn to ground;
        connect powerSection.ground to ground;
        connect pulseSection.ground to ground;
        connect switchSection.ground to ground;
        connect analogSection.ground to ground;
        connect buzzerSection.ground to ground;

        // Which J1 pin carries each signal
        allocate skiPower.batteryPower to j1.pin1;
        allocate skiPower.groundReturn to j1.pin2;
        allocate startSense to j1.pin3;
        allocate tachInput to j1.pin4;
        allocate warningInput.oh1Signal to j1.pin5;
        allocate warningInput.oh2Signal to j1.pin6;
        allocate warningInput.exhSignal to j1.pin7;
        allocate paddleInput.paddleSupply to j1.pin8;
        allocate paddleInput.paddlePulses to j1.pin9;
        allocate fuelInput.fuelResistance to j1.pin10;
        allocate oilInput.oilResistance to j1.pin11;
        allocate buzzerOutput to j1.pin12;
    }

    // =========================================================================
    // Adapter harness
    // =========================================================================

    part def AdapterHarness {
        doc /* Plugs into the ski's own connectors, so the ski's harness stays uncut (CON-1). The
             * sensor grounds join at J1-2 and the buzzer's + lead joins J1-1; every other wire
             * passes straight through to J1. Built with new connectors, which leaves the dead
             * meter's pigtails whole as a fallback (OI-12). */

        // Ski side
        port skiPower : SkiPowerPort;
        port startSense : StartSensePort;
        port tachInput : TachPort;
        port warningInput : WarningPort;
        port paddleInput : PaddlePort;
        port fuelInput : FuelPort;
        port oilInput : OilPort;
        port buzzerOutput : BuzzerPort;
        port buzzerPlus : Terminal { doc /* Buzzer + lead (L/R), joined to J1-1 here. */ }

        // Board side
        port boardPower : ~SkiPowerPort;
        port boardStart : ~StartSensePort;
        port boardTach : ~TachPort;
        port boardWarning : ~WarningPort;
        port boardPaddle : ~PaddlePort;
        port boardFuel : ~FuelPort;
        port boardOil : ~OilPort;
        port boardBuzzer : ~BuzzerPort;

        part j1Plug : HarnessConnector;

        // Ski-side connectors, identified from photos of the stock meter's harness (spec 6.6)
        part mainConnector : MeterConnector {
            doc /* Power, tach and warnings. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "TBD-16"; }
            :>> housingColor = "natural"; :>> ways = 6;
            :>> housingPartNumber = "6180-6181"; :>> matingPartNumber = "6189-6171";
            :>> contact = ContactKind::socket;
            :>> wires = ("R", "B", "G", "Gy/B", "Gy/R", "Gy/Y");
        }
        part startConnector : MeterConnector {
            doc /* Start wire. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "TBD-16"; }
            :>> housingColor = "white"; :>> ways = 1;
            :>> housingPartNumber = "6187-1171"; :>> matingPartNumber = "6180-1181";
            :>> contact = ContactKind::pin;
            :>> wires = ("Ch");
        }
        part paddleConnector : MeterConnector {
            doc /* Paddle-wheel sensor. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "TBD-16"; }
            :>> housingColor = "white"; :>> ways = 3;
            :>> housingPartNumber = "6180-3241"; :>> matingPartNumber = "6187-3231";
            :>> contact = ContactKind::socket;
            :>> wires = ("R/W", "Y", "B");
        }
        part fuelConnector : MeterConnector {
            doc /* Fuel sender. The meter side is a socket. 6180-2593 (mate 6187-2583) is proposed, not confirmed: the openings look different. */
            @ValueStatus { kind = ValueStatusKind::tbd; specRef = "TBD-16"; }
            :>> housingColor = "green"; :>> ways = 2;
            :>> contact = ContactKind::socket;
            :>> wires = ("W/L", "B");
        }
        part oilConnector : MeterConnector {
            doc /* Oil level sensor. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "TBD-16"; }
            :>> housingColor = "white"; :>> ways = 2;
            :>> housingPartNumber = "6180-2321"; :>> matingPartNumber = "6187-2311";
            :>> contact = ContactKind::socket;
            :>> wires = ("L", "B");
        }
        part buzzerConnector : MeterConnector {
            doc /* Stock buzzer. The mating half is the black version of 6187-2311. */
            @ValueStatus { kind = ValueStatusKind::assumption; specRef = "TBD-16"; }
            :>> housingColor = "black"; :>> ways = 2;
            :>> housingPartNumber = "6180-2322"; :>> matingPartNumber = "6187-2311";
            :>> contact = ContactKind::socket;
            :>> wires = ("L/R", "L/B");
        }

        bind skiPower.batteryPower = boardPower.batteryPower;
        bind skiPower.groundReturn = boardPower.groundReturn;
        bind startSense.startSignal = boardStart.startSignal;
        bind tachInput.tachPulses = boardTach.tachPulses;
        bind warningInput.oh1Signal = boardWarning.oh1Signal;
        bind warningInput.oh2Signal = boardWarning.oh2Signal;
        bind warningInput.exhSignal = boardWarning.exhSignal;
        bind paddleInput.paddleSupply = boardPaddle.paddleSupply;
        bind paddleInput.paddlePulses = boardPaddle.paddlePulses;
        bind fuelInput.fuelResistance = boardFuel.fuelResistance;
        bind oilInput.oilResistance = boardOil.oilResistance;
        bind buzzerOutput.buzzerDrive = boardBuzzer.buzzerDrive;
        connect skiPower.batteryPower to buzzerPlus;
        connect paddleInput.groundReturn to skiPower.groundReturn;
        connect fuelInput.groundReturn to skiPower.groundReturn;
        connect oilInput.groundReturn to skiPower.groundReturn;
    }

    // =========================================================================
    // Qualia and firmware
    // =========================================================================

    part def DashFirmware {
        doc /* Planned; not started. Performs the functions in spec 5.9 and runs the modes and
             * alerts side by side. */

        port logicPulses : ~LogicPulsePort;
        port hold : HoldPort;
        port buzzerCommand : BuzzerCommandPort;
        port i2cBus : I2cPort;
        port displayData : DisplayDataPort;
        port rideData : RideDataPort;

        attribute mainLoopAlive : Boolean { doc /* The main loop has reported in. False after a hang. */ }
        attribute bootComplete : Boolean { doc /* Setup has finished since the last reset. */ }

        item readings : SensorReadings {
            attribute :>> rpm = measureEngineSpeed.rpm;
            attribute :>> gpsSpeed = readGps.gpsSpeed;
            attribute :>> paddleSpeed = measurePaddleSpeed.paddleSpeed;
            attribute :>> fuelLevel = readAnalogInputs.fuelLevel;
            attribute :>> oilLevel = readAnalogInputs.oilLevel;
            attribute :>> batteryVoltage = readAnalogInputs.batteryVoltage;
            attribute :>> waterTemperature = readAnalogInputs.waterTemperature;
            attribute :>> leanAngle = readImu.leanAngle;
            attribute :>> gForce = readImu.gForce;
            attribute :>> hasGpsLock = readGps.hasGpsLock;
        }

        // Power and supervision
        perform action managePower : ManagePower {
            in item readings = DashFirmware::readings;
            in attribute tachPulsesPresent = measureEngineSpeed.tachPulsesPresent;
        }
        perform action superviseFirmware : SuperviseFirmware {
            in attribute isAlive = mainLoopAlive;
        }

        // Sensing
        perform action measureEngineSpeed : MeasureEngineSpeed {
            in item tachLogic = logicPulses.tachLogic;
        }
        perform action measurePaddleSpeed : MeasurePaddleSpeed {
            in item paddleLogic = logicPulses.paddleLogic;
            in attribute distancePerPulse = learnPaddleFactor.distancePerPulse;
        }
        perform action learnPaddleFactor : LearnPaddleFactor {
            in item paddleLogic = logicPulses.paddleLogic;
            in attribute gpsSpeed = readGps.gpsSpeed;
            in attribute hasGpsLock = readGps.hasGpsLock;
        }
        perform action readGps : ReadGps { in item gpsData = i2cBus.i2cData; }
        perform action readAnalogInputs : ReadAnalogInputs;
        perform action readSwitchInputs : ReadSwitchInputs { in item expanderData = i2cBus.i2cData; }
        perform action readImu : ReadImu { in item imuData = i2cBus.i2cData; }

        // Alarms
        perform action evaluateAlarms : EvaluateAlarms {
            in attribute tachPulsesPresent = measureEngineSpeed.tachPulsesPresent;
            in attribute oh1Active = readSwitchInputs.oh1Active;
            in attribute oh2Active = readSwitchInputs.oh2Active;
            in attribute exhActive = readSwitchInputs.exhActive;
            in attribute oilLevel = readAnalogInputs.oilLevel;
            in attribute fuelLevel = readAnalogInputs.fuelLevel;
        }
        perform action driveBuzzer : DriveBuzzer {
            in attribute beepPattern = evaluateAlarms.beepPattern;
        }

        // Display and data
        perform action renderDisplay : RenderDisplay {
            in item readings = DashFirmware::readings;
            in item totals = accumulateTotals.totals;
            in attribute topSpeed = accumulateTotals.topSpeed;
            in attribute showSummary = managePower.showSummary;
            in attribute showStatus = managePower.showStatus;
            in attribute nextScreenRequested = handleButtons.nextScreenRequested;
            in attribute overheat1Alert = evaluateAlarms.overheat1Alert;
            in attribute overheat2Alert = evaluateAlarms.overheat2Alert;
            in attribute exhaustAlert = evaluateAlarms.exhaustAlert;
            in attribute lowOilAlert = evaluateAlarms.lowOilAlert;
            in attribute lowFuelAlert = evaluateAlarms.lowFuelAlert;
        }
        perform action accumulateTotals : AccumulateTotals {
            in item readings = DashFirmware::readings;
            in attribute tachPulsesPresent = measureEngineSpeed.tachPulsesPresent;
            in item restoredTotals = persistTotals.restoredTotals;
            in attribute tripResetRequested = handleButtons.tripResetRequested;
        }
        perform action persistTotals : PersistTotalsToFlash {
            in item totals = accumulateTotals.totals;
            in attribute saveRequested = managePower.saveRequested;
        }
        perform action handleButtons : HandleButtons {
            in attribute modePressed = readSwitchInputs.modePressed;
            in attribute tripPressed = readSwitchInputs.tripPressed;
        }
        perform action logRide : LogRide {
            in item readings = DashFirmware::readings;
            in attribute latitude = readGps.latitude;
            in attribute longitude = readGps.longitude;
        }
        perform action exportGpx : ExportGpx { in item rideLog = logRide.rideLog; }

        // Outputs
        bind hold.holdCommand = managePower.holdCommand;
        bind buzzerCommand.buzzerCommand = driveBuzzer.buzzerCommand;
        bind displayData.pixelData = renderDisplay.pixelData;
        bind rideData.gpxFile = exportGpx.gpxFile;

        exhibit state operation : DashOperation {
            doc /* managePower steps through the modes, evaluateAlarms through the alerts. */
            state :>> modes {
                attribute :>> engineStopDetectTime = measureEngineSpeed.engineStopDetectTime;
            }
        }
        bind operation.modes.tachPulsesPresent = measureEngineSpeed.tachPulsesPresent;
        bind operation.modes.batteryVoltage = readAnalogInputs.batteryVoltage;
        bind operation.modes.holdCommand = managePower.holdCommand;
        bind operation.modes.totals = accumulateTotals.totals;
        bind operation.modes.rpm = measureEngineSpeed.rpm;
        bind operation.modes.tachPulseDuration = measureEngineSpeed.tachPulseDuration;
        bind operation.modes.bootComplete = bootComplete;
        bind operation.modes.watchdogExpired = superviseFirmware.releaseHold;
        bind operation.modes.showSummary = managePower.showSummary;
        bind operation.modes.showStatus = managePower.showStatus;
        bind operation.modes.saveRequested = managePower.saveRequested;
        bind operation.alerts.oh1Active = readSwitchInputs.oh1Active;
        bind operation.alerts.oh2Active = readSwitchInputs.oh2Active;
        bind operation.alerts.exhActive = readSwitchInputs.exhActive;
        bind operation.alerts.lowOil = evaluateAlarms.lowOilAlert;
        bind operation.alerts.lowFuel = evaluateAlarms.lowFuelAlert;
        bind operation.alerts.beepPattern = evaluateAlarms.beepPattern;
    }

    part def QualiaBoard :> ElectronicPart {
        doc /* Adafruit Qualia ESP32-S3. Supplies 3V3 and the I2C pull-ups; add no others. */
        @Issue { text = "OI-13: power enters through USB-C, which may block USB programming once installed."; }
        attribute :>> partNumber = "Adafruit #5800";

        port power5V : ~Power5VPort;
        port logicPulses : ~LogicPulsePort;
        port hold : HoldPort;
        port buzzerCommand : BuzzerCommandPort;
        port i2cBus : I2cPort;
        port displayData : DisplayDataPort;
        port rideData : RideDataPort;

        part dashFirmware : DashFirmware;

        part displayExpander {
            doc /* Built in; used by the display. Listed because it takes a bus address. */
            attribute partNumber : String = "PCA9554A";
            attribute i2cAddress : Natural = 63;
            attribute i2cAddressHex : String = "0x3F";
        }

        // Pin assignments, spec table 6.2
        part pinA0 : ControllerPin {
            :>> pinName = "A0"; :>> net = "TACH"; :>> pinUse = PinUseKind::input;
            :>> note = "Hardware pulse counter";
        }
        part pinA1 : ControllerPin {
            :>> pinName = "A1"; :>> net = "PADDLE"; :>> pinUse = PinUseKind::input;
            :>> note = "Hardware pulse counter. Leave the backlight-PWM jumper open";
        }
        part pinSck : ControllerPin {
            :>> pinName = "SCK"; :>> net = "HOLD"; :>> pinUse = PinUseKind::output;
            :>> note = "High keeps power on";
        }
        part pinMosi : ControllerPin {
            :>> pinName = "MOSI"; :>> net = "BUZZER"; :>> pinUse = PinUseKind::output;
            :>> note = "High sounds the buzzer";
        }
        part pinMiso : ControllerPin {
            :>> pinName = "MISO"; :>> net = "spare"; :>> pinUse = PinUseKind::spare;
            :>> note = "May take the MCP23008 INT line";
        }
        part pinCs : ControllerPin {
            :>> pinName = "CS"; :>> net = "spare"; :>> pinUse = PinUseKind::spare;
        }
        part pinTx : ControllerPin {
            :>> pinName = "TX"; :>> net = "spare"; :>> pinUse = PinUseKind::spare;
        }
        part stemmaQt : ControllerPin {
            :>> pinName = "STEMMA QT"; :>> net = "I2C, 3V3"; :>> pinUse = PinUseKind::bidirectional;
            :>> note = "Bus, and 3.3 V supply for the perfboard logic";
        }
        part pin5V : ControllerPin {
            :>> pinName = "5V, GND"; :>> net = "+5V"; :>> pinUse = PinUseKind::power;
            :>> note = "From U1 through a power-only USB-C pigtail";
        }

        allocate logicPulses.tachLogic to pinA0;
        allocate logicPulses.paddleLogic to pinA1;
        allocate hold to pinSck;
        allocate buzzerCommand to pinMosi;
        allocate i2cBus to stemmaQt;
        allocate power5V to pin5V;

        connect power5V.groundReturn to i2cBus.groundReturn;

        bind logicPulses = dashFirmware.logicPulses;
        bind hold = dashFirmware.hold;
        bind buzzerCommand = dashFirmware.buzzerCommand;
        bind i2cBus = dashFirmware.i2cBus;
        bind displayData = dashFirmware.displayData;
        bind rideData = dashFirmware.rideData;
    }

    // =========================================================================
    // Other dash modules
    // =========================================================================

    part def RoundDisplay :> ElectronicPart {
        doc /* 2.1" round, no touch. Leave the Qualia's +25, +50 and +100 backlight jumpers open:
             * this display's limit is the default 25 mA. */
        attribute :>> partNumber = "Adafruit #5806";
        attribute diagonal : LengthValue = 2.1 [USCustomaryUnits::'in'];
        attribute widthPixels : Positive = 480;
        attribute heightPixels : Positive = 480;
        port displayData : ~DisplayDataPort;
        port riderDisplay : RiderDisplayPort;
    }

    part def GpsReceiver :> ElectronicPart {
        attribute :>> partNumber = "u-blox NEO-M9N";
        attribute i2cAddress : Natural = 66;
        attribute i2cAddressHex : String = "0x42";
        port i2c : ~I2cPort;
        port gnssInput : GnssPort;
    }

    part def ImuModule :> ElectronicPart {
        doc /* Mounted flat, axes lined up with the ski. Firmware corrects a tilted mount. */
        attribute :>> partNumber = "LSM6DSOX";
        attribute i2cAddress : Natural = 106;
        attribute i2cAddressHex : String = "0x6A";
        port i2c : ~I2cPort;
    }

    abstract part def PanelButton :> ElectronicPart {
        doc /* Momentary, 16 mm, IP67. */
        attribute bodyDiameter : LengthValue = 16 [mm];
        port face : PressPort;
        port contactA : Terminal;
        port contactB : Terminal;
    }

    part def ModeButton :> PanelButton {
        doc /* Switches 12 V, so it can wake the dash with the engine off. */
        attribute :>> refDes = "BTN1";
    }

    part def TripButton :> PanelButton {
        doc /* A plain 3.3 V button to ground. */
        attribute :>> refDes = "BTN2";
    }

    part def WaterTempProbe :> ElectronicPart {
        doc /* Added sensor on the cooling outlet. For display only (A-3). */
        attribute nominalResistance : ResistanceValue = 10 ['kΩ'] { doc /* At 25 deg C. */ }
        attribute betaValue : ThermodynamicTemperatureValue = 3950 [K];
        port probeOutput : ProbePort;
    }

    part def DisplayWindow {
        doc /* Clear cover over the display. Design not started (TBD-15). */
    }

    part def DashHousing {
        doc /* Weather protection. Design not started (TBD-15). */
        part displayWindow : DisplayWindow;
    }

    // =========================================================================
    // The system of interest
    // =========================================================================

    part def ReplacementDash {
        doc /* The digital dash that replaces the dead meter. Planned; only a display mockup
             * exists. Attributes without a value are to be measured. Attributes with a
             * value are targets, settings or calculations, as each one's ValueStatus says. */

        // ---- Boundary ports ----
        port skiPower : SkiPowerPort;
        port startSense : StartSensePort;
        port tachInput : TachPort;
        port warningInput : WarningPort;
        port paddleInput : PaddlePort;
        port fuelInput : FuelPort;
        port oilInput : OilPort;
        port buzzerOutput : BuzzerPort;
        port riderButtons : ButtonPort;
        port riderDisplay : RiderDisplayPort;
        port gnssInput : GnssPort;
        port rideData : RideDataPort;

        // ---- Performance, unmeasured: no value until tested ----
        attribute wakeDelay : DurationValue {
            doc /* Start wire at 12 V to 5 V rail up. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "PWR-1"; }
        }
        attribute buttonWakeDelay : DurationValue {
            doc /* BTN1 press to 5 V rail up. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "PWR-2"; }
        }
        attribute holdDelay : DurationValue {
            doc /* 5 V rail up to HOLD high. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "PWR-3"; }
        }
        attribute offStateCurrent : ElectricCurrentValue {
            doc /* Supply current at 12.6 V when off. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "PWR-7"; }
        }
        attribute reversePolarityCurrent : ElectricCurrentValue {
            doc /* Supply current with a reversed 12 V supply. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "PWR-11"; }
        }
        attribute hangReleaseDelay : DurationValue {
            doc /* Firmware hang to HOLD released. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "PWR-15"; }
        }
        attribute rpmErrorFraction : Real {
            doc /* Largest relative rpm error over 1,350 to 9,000 rpm; 0.01 is 1 %. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "SNS-1"; }
        }
        attribute paddleSpeedError : SpeedValue {
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "SNS-4"; }
        }
        attribute gpsSpeedError : SpeedValue {
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "SNS-7"; }
        }
        attribute batteryVoltageError : ElectricPotentialDifferenceValue {
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "SNS-12"; }
        }
        attribute waterTemperatureError : TemperatureDifferenceValue {
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "SNS-13"; }
        }
        attribute totalsLossTime : DurationValue {
            doc /* Accumulation lost when power is cut at the worst moment. */
            @ValueStatus { kind = ValueStatusKind::unmeasured; specRef = "DAT-1"; }
        }

        // ---- Calculated from the design, not measured ----
        attribute minWakeHold : DurationValue default 2.4 [s] {
            doc /* Worst case: 0.1 s press at 11.5 V, low C2, high Q2 threshold, zener leakage. About 7 s is typical. */
            @ValueStatus { kind = ValueStatusKind::calculated; specRef = "AN-1, PWR-4"; }
        }
        attribute maxTachRestLevel : ElectricPotentialDifferenceValue default 40 [V] {
            doc /* Highest steady tach level at which the latch is sure to release. C7 blocks any
                 * steady level; 40 V is the limit of the tach input (SNS-2). */
            @ValueStatus { kind = ValueStatusKind::calculated; specRef = "AN-9, PWR-8"; }
        }

        // ---- Design targets ----
        attribute minSupplyVoltage : ElectricPotentialDifferenceValue default 11.5 [V] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-9"; }
        }
        attribute maxSupplyVoltage : ElectricPotentialDifferenceValue default 16 [V] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-9"; }
        }
        attribute survivableDipVoltage : ElectricPotentialDifferenceValue default 7 [V] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-10"; }
        }
        attribute survivableDipTime : DurationValue default 2 [s] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-10"; }
        }
        attribute minTachAmplitude : ElectricPotentialDifferenceValue default 5 [V] {
            doc /* Marginal on the simulator's 5 V setting (OI-9). */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "SNS-2"; }
        }
        attribute maxTachAmplitude : ElectricPotentialDifferenceValue default 40 [V] {
            doc /* R7 dissipates 0.68 W at a steady 40 V, within its 1 W rating (AN-6). */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "SNS-2"; }
        }
        attribute paddleSupplyVoltage : ElectricPotentialDifferenceValue
            default interfaceBoard.pulseSection.sensorSupply.outputVoltage {
            doc /* Nominal U4 output; sags with a low battery (OI-10). */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "SNS-5"; }
        }
        attribute buzzerSinkCurrent : ElectricCurrentValue default 150 [mA] {
            doc /* Drive for this current is marginal (OI-8). */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "ALM-7"; }
        }
        attribute engineHoursResolution : DurationValue default 0.1 [h] {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "DSP-10"; }
        }

        // ---- Settings held in firmware ----
        attribute afterRideDelay : DurationValue
            = qualia.dashFirmware.operation.modes.afterRideDelay {
            doc /* Engine stop to 5 V off, as set. */
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-6"; }
        }
        attribute buttonWakeTimeout : DurationValue
            = qualia.dashFirmware.operation.modes.buttonWakeTimeout {
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::proposed); specRef = "TBD-3"; }
        }
        attribute engineStopDetectTime : DurationValue
            = qualia.dashFirmware.measureEngineSpeed.engineStopDetectTime {
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::proposed); specRef = "TBD-4"; }
        }
        attribute lowBatteryThreshold : ElectricPotentialDifferenceValue
            = qualia.dashFirmware.operation.modes.lowBatteryThreshold {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-14"; }
        }
        attribute lowBatteryDelay : DurationValue
            = qualia.dashFirmware.operation.modes.lowBatteryDelay {
            @ValueStatus { kind = ValueStatusKind::designTarget; specRef = "PWR-14"; }
        }
        attribute lowFuelThreshold : Real
            = qualia.dashFirmware.evaluateAlarms.lowFuelThreshold {
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-8"; }
        }
        attribute tachPulsesPerRev : Real
            = qualia.dashFirmware.measureEngineSpeed.pulsesPerRev {
            @ValueStatus { kind = (ValueStatusKind::tbd, ValueStatusKind::placeholder); specRef = "TBD-1"; }
        }

        // ---- Parts ----
        part adapterHarness : AdapterHarness;
        part interfaceBoard : InterfaceBoard;
        part qualia : QualiaBoard;
        part roundDisplay : RoundDisplay;
        part gpsReceiver : GpsReceiver;
        part imu : ImuModule;
        part modeButton : ModeButton;
        part tripButton : TripButton;
        part waterTempProbe : WaterTempProbe;
        part housing : DashHousing;

        // ---- Boundary to the parts behind it ----
        bind skiPower = adapterHarness.skiPower;
        bind startSense = adapterHarness.startSense;
        bind tachInput = adapterHarness.tachInput;
        bind warningInput = adapterHarness.warningInput;
        bind paddleInput = adapterHarness.paddleInput;
        bind fuelInput = adapterHarness.fuelInput;
        bind oilInput = adapterHarness.oilInput;
        bind buzzerOutput = adapterHarness.buzzerOutput;
        bind riderButtons.modePress = modeButton.face.press;
        bind riderButtons.tripPress = tripButton.face.press;
        bind riderDisplay = roundDisplay.riderDisplay;
        bind gnssInput = gpsReceiver.gnssInput;
        bind rideData = qualia.rideData;

        // ---- Harness to interface board, J1 ----
        interface harnessPower : PowerInterface
            connect skiSide ::> adapterHarness.boardPower to dashSide ::> interfaceBoard.skiPower;
        interface harnessStart : StartInterface
            connect skiSide ::> adapterHarness.boardStart to dashSide ::> interfaceBoard.startSense;
        interface harnessTach : TachInterface
            connect skiSide ::> adapterHarness.boardTach to dashSide ::> interfaceBoard.tachInput;
        interface harnessWarning : WarningInterface
            connect skiSide ::> adapterHarness.boardWarning to dashSide ::> interfaceBoard.warningInput;
        interface harnessPaddle : PaddleInterface
            connect skiSide ::> adapterHarness.boardPaddle to dashSide ::> interfaceBoard.paddleInput;
        interface harnessFuel : FuelInterface
            connect skiSide ::> adapterHarness.boardFuel to dashSide ::> interfaceBoard.fuelInput;
        interface harnessOil : OilInterface
            connect skiSide ::> adapterHarness.boardOil to dashSide ::> interfaceBoard.oilInput;
        interface harnessBuzzer : BuzzerInterface
            connect dashSide ::> interfaceBoard.buzzerOutput to skiSide ::> adapterHarness.boardBuzzer;

        // ---- Interface board to Qualia ----
        interface supply5VLink : Power5VInterface
            connect supplySide ::> interfaceBoard.supply5V to loadSide ::> qualia.power5V;
        interface holdLink : HoldInterface
            connect controllerSide ::> qualia.hold to latchSide ::> interfaceBoard.hold;
        interface logicPulseLink : LogicPulseInterface
            connect boardSide ::> interfaceBoard.logicPulses to controllerSide ::> qualia.logicPulses;
        interface buzzerCommandLink : BuzzerCommandInterface
            connect controllerSide ::> qualia.buzzerCommand to driverSide ::> interfaceBoard.buzzerCommand;

        // ---- I2C bus: one controller, four devices ----
        interface adcBus : I2cInterface
            connect controllerSide ::> qualia.i2cBus
            to deviceSide ::> interfaceBoard.analogSection.adc.i2c;
        interface expanderBus : I2cInterface
            connect controllerSide ::> qualia.i2cBus
            to deviceSide ::> interfaceBoard.switchSection.ioExpander.i2c;
        interface gpsBus : I2cInterface
            connect controllerSide ::> qualia.i2cBus to deviceSide ::> gpsReceiver.i2c;
        interface imuBus : I2cInterface
            connect controllerSide ::> qualia.i2cBus to deviceSide ::> imu.i2c;
        connect qualia.i2cBus.supply3V3 to interfaceBoard.v3v3;

        // ---- Display, probe and buttons ----
        interface displayLink : DisplayDataInterface
            connect controllerSide ::> qualia.displayData to displaySide ::> roundDisplay.displayData;
        interface probeLink : ProbeInterface
            connect probeSide ::> waterTempProbe.probeOutput to boardSide ::> interfaceBoard.probeInput;
        connect interfaceBoard.j2.v12p to modeButton.contactA;
        connect modeButton.contactB to interfaceBoard.j2.btn1;
        connect interfaceBoard.j2.btn2 to tripButton.contactA;
        connect tripButton.contactB to interfaceBoard.j2.gnd;

        // ---- Hardware quantities seen by the firmware and the modes ----
        bind qualia.dashFirmware.readAnalogInputs.fuelVoltage
            = interfaceBoard.analogSection.adc.ain0.net.voltage;
        bind qualia.dashFirmware.readAnalogInputs.oilVoltage
            = interfaceBoard.analogSection.adc.ain1.net.voltage;
        bind qualia.dashFirmware.readAnalogInputs.batterySenseVoltage
            = interfaceBoard.analogSection.adc.ain2.net.voltage;
        bind qualia.dashFirmware.readAnalogInputs.probeVoltage
            = interfaceBoard.analogSection.adc.ain3.net.voltage;
        bind qualia.dashFirmware.operation.modes.startSignal = startSense.startSignal;
        bind qualia.dashFirmware.operation.modes.tachPulses = tachInput.tachPulses;
        bind qualia.dashFirmware.operation.modes.batteryPower = skiPower.batteryPower;
        bind qualia.dashFirmware.operation.modes.modeButton = modeButton.face;
        bind qualia.dashFirmware.operation.modes.wakeVoltage
            = interfaceBoard.powerSection.wakeNode.net.voltage;

        // The dash as a whole shows the modes: the latch owns off and waking.
        exhibit qualia.dashFirmware.operation;
    }
}
