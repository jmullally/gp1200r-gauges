package DashAnalysis {
    doc
    /*
     * Section 7 of the system specification: calculations AN-1 to AN-11, worked cases
     * and checks of the design against its limits.
     *
     * Every value here is a Real in base SI units (volts, ohms, farads, amperes, watts,
     * seconds, hertz) unless its name says otherwise. The pilot implementation can parse
     * quantities with units but cannot evaluate arithmetic on them, and these
     * calculations are meant to be run.
     *
     * To evaluate a calculation, name it with arguments: WakeHoldTime(1.0E6, 4.7E-6, 11.88, 3.0).
     * To evaluate a check, invoke it: DesignChecks::r7RatingAt40V().
     */

    private import ScalarValues::*;
    private import RealFunctions::*;
    private import DashRequirements::*;

    public import MathHelpers::*;
    public import Calculations::*;
    public import DesignValues::*;
    public import WorkedCases::*;
    public import DesignChecks::*;

    enum def ExpectedResultKind {
        doc /* What a design check evaluates to for the design as drawn. */
        passes;
        fails;
    }

    metadata def DesignCheck {
        doc /* Marks a check and records its known result. A failing check names the open item it shows. */
        attribute expected : ExpectedResultKind;
        attribute openItemId : String [0..1];
    }

    metadata def DatasheetValue {
        doc /* A general datasheet figure (dagger in the specification), not from the project sources. Check against the part bought. */
    }

    metadata def <evidenceFor> EvidenceFor {
        doc /* The client analysis supports the supplier requirement, whose method includes analysis. */
        :>> annotatedElement : SysML::Dependency;
    }

    package MathHelpers {
        doc /* The kernel function library has no logarithm or exponential, so both are built from powers. */

        calc def NaturalLog {
            doc /* Symmetric-difference form. Relative error is below 1E-7 for x between 0.05 and 20. */
            in x : Real;
            return : Real = (x ** 0.0001 - x ** (-0.0001)) / 0.0002;
        }

        calc def Exponential {
            in x : Real;
            return : Real = 2.718281828459045 ** x;
        }

        calc def Magnitude {
            in x : Real;
            return : Real = if x < 0.0 ? 0.0 - x else x;
        }
    }

    package Calculations {
        calc def <'AN-1'> WakeHoldTime {
            doc /* Time for C2 to discharge through R3 from the starting voltage to the threshold of Q2. */
            in bleedOhms : Real;
            in capacitanceFarads : Real;
            in startVolts : Real;
            in thresholdVolts : Real;
            return holdSeconds : Real = bleedOhms * capacitanceFarads * NaturalLog(startVolts / thresholdVolts);
        }

        calc def WakeStartVoltage {
            doc /* AN-1 helper. WAKE voltage after one diode drop, the 10 kilohm series resistor and R3. */
            in sourceVolts : Real;
            in seriesOhms : Real;
            in bleedOhms : Real;
            return startVolts : Real = (sourceVolts - 0.6) * bleedOhms / (bleedOhms + seriesOhms);
        }

        calc def WakeHoldTimeWithLeakage {
            doc /* AN-1 worst case. As WakeHoldTime, with a constant leakage current through the clamp zener. */
            in bleedOhms : Real;
            in capacitanceFarads : Real;
            in startVolts : Real;
            in thresholdVolts : Real;
            in leakageAmps : Real;
            return holdSeconds : Real = bleedOhms * capacitanceFarads
                * NaturalLog((startVolts + leakageAmps * bleedOhms) / (thresholdVolts + leakageAmps * bleedOhms));
        }

        calc def WakeVoltageAfterPress {
            doc /* AN-1 helper. Voltage that C2 reaches during a press. */
            in finalVolts : Real;
            in pressSeconds : Real;
            in capacitanceFarads : Real;
            in seriesOhms : Real;
            in bleedOhms : Real;
            return wakeVolts : Real = finalVolts * (1.0 - Exponential(0.0 - pressSeconds * (bleedOhms + seriesOhms) / (capacitanceFarads * bleedOhms * seriesOhms)));
        }

        calc def <'AN-2'> PulseFrequency {
            doc /* Pulse rate from shaft speed. */
            in rpm : Real;
            in pulsesPerRev : Real;
            return frequencyHertz : Real = rpm * pulsesPerRev / 60.0;
        }

        calc def <'AN-3'> PullupVoltage {
            doc /* ADC input voltage for a resistive sender with a pull-up to 3.3 V. */
            in supplyVolts : Real;
            in pullupOhms : Real;
            in senderOhms : Real;
            return inputVolts : Real = supplyVolts * senderOhms / (pullupOhms + senderOhms);
        }

        calc def <'AN-4'> BatterySense {
            doc /* Voltage at ain2: battery less the drop in D1 and Q1, divided by the 47k / 10k divider. */
            in batteryVolts : Real;
            in dropVolts : Real;
            return inputVolts : Real = (batteryVolts - dropVolts) / 5.7;
        }

        calc def BatterySenseError {
            doc /* AN-4 helper. Battery reading error at the given voltage, for a top and bottom resistor off by the given fractions. */
            in batteryVolts : Real;
            in topFraction : Real;
            in bottomFraction : Real;
            return errorVolts : Real = batteryVolts
                * (5.7 * 10.0 * (1.0 + bottomFraction) / (47.0 * (1.0 + topFraction) + 10.0 * (1.0 + bottomFraction)) - 1.0);
        }

        calc def ThermistorResistance {
            doc /* AN-5 helper. Beta equation for the 10k, B 3950 probe. */
            in celsius : Real;
            return probeOhms : Real = 10000.0 * Exponential(3950.0 * (1.0 / (celsius + 273.15) - 1.0 / 298.15));
        }

        calc def <'AN-5'> ThermistorVoltage {
            doc /* Voltage at ain3 for a cooling-water temperature. */
            in celsius : Real;
            return inputVolts : Real = 3.3 * ThermistorResistance(celsius) / (ThermistorResistance(celsius) + 10000.0);
        }

        calc def TachLedCurrent {
            doc /* AN-6 helper. Current through R7 and the LED of U2, with 1.2 V assumed across the LED. */
            in tachVolts : Real;
            in seriesOhms : Real;
            return currentAmps : Real = (tachVolts - 1.2) / seriesOhms;
        }

        calc def <'AN-6'> TachResistorPower {
            doc /* Heat in R7 at a steady tach level. A square wave with half duty has half of this. */
            in tachVolts : Real;
            in seriesOhms : Real;
            return powerWatts : Real = TachLedCurrent(tachVolts, seriesOhms) ** 2.0 * seriesOhms;
        }

        calc def TachLevelAtPower {
            doc /* AN-6 helper. The steady tach level that puts the given power into R7. */
            in powerWatts : Real;
            in seriesOhms : Real;
            return tachVolts : Real = 1.2 + (powerWatts * seriesOhms) ** 0.5;
        }

        calc def <'AN-7'> OffStateDrain {
            doc /* Charge taken from the battery at a steady off-state current. */
            in currentAmps : Real;
            in hours : Real;
            return ampHours : Real = currentAmps * hours;
        }

        calc def <'AN-8'> GateVoltage {
            doc /* Gate-source voltage of Q1 when on, after 0.4 V in D1. Negative turns the P-channel part on. */
            in batteryVolts : Real;
            in gateSourceOhms : Real;
            in gateSeriesOhms : Real;
            return gateVolts : Real = 0.0 - (batteryVolts - 0.4) * gateSourceOhms / (gateSourceOhms + gateSeriesOhms);
        }

        calc def <'AN-9'> TachLineRestLevel {
            doc /* Rise of WAKE when the tach line jumps once from 0 V to a steady level. C7 passes nothing after that. Capped by the 12 V clamp. */
            in restVolts : Real;
            in couplingFarads : Real;
            in wakeFarads : Real;
            return wakeVolts : Real =
                if restVolts <= 0.6 ? 0.0
                else if (restVolts - 0.6) * couplingFarads / (couplingFarads + wakeFarads) > 12.0 ? 12.0
                else (restVolts - 0.6) * couplingFarads / (couplingFarads + wakeFarads);
        }

        calc def TachPumpVoltage {
            doc /* AN-9 helper. Voltage at which steady pulses hold WAKE: two diode drops, then C7 as a source resistance of 1/(f C7) into R3. */
            in swingVolts : Real;
            in pulseHertz : Real;
            in couplingFarads : Real;
            in bleedOhms : Real;
            return wakeVolts : Real =
                (swingVolts - 1.2) * pulseHertz * couplingFarads * bleedOhms / (1.0 + pulseHertz * couplingFarads * bleedOhms);
        }

        calc def SimulatorRestVoltage {
            doc /* AN-9 helper. Tach line level when the simulator is stopped: pull-up R1 (simulator) loaded by R7 and the LED of U2. */
            in pullupVolts : Real;
            in simulatorPullupOhms : Real;
            in seriesOhms : Real;
            return restVolts : Real = pullupVolts - simulatorPullupOhms * (pullupVolts - 1.2) / (simulatorPullupOhms + seriesOhms);
        }

        calc def <'AN-10'> BuzzerBaseDrive {
            doc /* Base current of Q4 from a 3.3 V GPIO pin. */
            in driveVolts : Real;
            in baseOhms : Real;
            return baseAmps : Real = (driveVolts - 0.7) / baseOhms;
        }

        calc def <'AN-11'> SoakCycleMargin {
            doc /* Time between the dash switching off and the next simulated start. */
            in nextStartSeconds : Real;
            in engineStopSeconds : Real;
            in shutoffDelaySeconds : Real;
            in latchReleaseSeconds : Real;
            return marginSeconds : Real = nextStartSeconds - engineStopSeconds - shutoffDelaySeconds - latchReleaseSeconds;
        }

        calc def SensorSupplyVoltage {
            doc /* OI-10 helper, not one of AN-1 to AN-11. Output of the 10 V regulator U4 after 0.4 V in D1 and its headroom. */
            in batteryVolts : Real;
            in headroomVolts : Real;
            return supplyVolts : Real =
                if batteryVolts - 0.4 - headroomVolts > 10.0 ? 10.0 else batteryVolts - 0.4 - headroomVolts;
        }
    }

    package DesignValues {
        doc /* Values of the design as drawn, and the requirement limits that the checks use. */

        attribute wakeBleedOhms : Real = 1.0E6 { doc /* R3 */ }
        attribute wakeSeriesOhms : Real = 10000.0;
        attribute wakeCapacitorFarads : Real = 4.7E-6 { doc /* C2 */ }
        attribute wakeStartVolts : Real = WakeStartVoltage(12.0, wakeSeriesOhms, wakeBleedOhms);
        attribute q2ThresholdMinVolts : Real = 0.8 { @DatasheetValue; }
        attribute q2ThresholdTypicalVolts : Real = 2.1 { @DatasheetValue; }
        attribute q2ThresholdMaxVolts : Real = 3.0 { @DatasheetValue; }
        attribute zenerLeakageAmps : Real = 5.0E-6 { @DatasheetValue; }

        attribute tachResistorOhms : Real = 2200.0 { doc /* R7 */ }
        attribute tachResistorRatingWatts : Real = 1.0 { doc /* R7 */ }
        attribute tachCouplingFarads : Real = 1.0E-7 { doc /* C7 */ }
        attribute driverLowVolts : Real = 0.9 { @DatasheetValue; doc /* ULN2003A output when on */ }
        attribute optoGuaranteedRatio : Real = 0.5 { @DatasheetValue; doc /* PC817 current transfer ratio at 5 mA; lower at less current. */ }
        attribute simulatorPullupOhms : Real = 1000.0 { doc /* R1 in the simulator */ }

        attribute gateSourceOhms : Real = 100000.0 { doc /* R1 on the interface board */ }
        attribute gateSeriesOhms : Real = 10000.0 { doc /* R2 */ }
        attribute gateClampVolts : Real = 15.0 { doc /* D3 */ }
        attribute q1ThresholdMaxVolts : Real = 4.0;
        attribute regulatorMinInputVolts : Real = 6.0 { doc /* U1, stated as about 6 V */ }
        attribute sensorSupplyHeadroomVolts : Real = 2.0 { @DatasheetValue; doc /* U4 */ }

        attribute batteryCapacityAmpHours : Real = 19.0;
        attribute buzzerBaseOhms : Real = 1000.0;
        attribute saturationGain : Real = 10.0 { doc /* Common rule for full saturation, not a limit of the part. */ }

        comment RequirementLimits /* Requirement limits repeated as plain numbers in base units so they can be evaluated. The owning requirement is named on each. */
        attribute holdDeadlineSeconds : Real = 1.0 { doc /* PWR-3 */ }
        attribute maxRiseSeconds : Real = 0.5 { doc /* PWR-1 and PWR-2 */ }
        attribute minPressSeconds : Real = 0.1 { doc /* PWR-4 */ @Proposed; }
        attribute minHoldSeconds : Real = 2.0 { doc /* PWR-4 */ @Proposed; }
        attribute shutoffDelaySeconds : Real = 60.0 { doc /* PWR-6 */ }
        attribute shutoffToleranceSeconds : Real = 10.0 { doc /* PWR-6 */ @Proposed; }
        attribute maxOffCurrentAmps : Real = 20.0E-6 { doc /* PWR-7 */ }
        attribute maxRestLevelVolts : Real = 14.4 { doc /* PWR-8 */ @Proposed; }
        attribute minSupplyVolts : Real = 11.5 { doc /* PWR-9 */ }
        attribute maxSupplyVolts : Real = 16.0 { doc /* PWR-9 */ }
        attribute dipVolts : Real = 7.0 { doc /* PWR-10 */ }
        attribute maxTachError : Real = 0.01 { doc /* SNS-1 */ }
        attribute maxTachVolts : Real = 40.0 { doc /* SNS-2 */ }
        attribute minPaddleSupplyVolts : Real = 9.5 { doc /* SNS-5: 10 V less 5 % */ @Proposed; }
        attribute fullOilMaxOhms : Real = 3.0 { doc /* SNS-10 */ }
        attribute maxBatteryErrorVolts : Real = 0.1 { doc /* SNS-12 */ }
        attribute buzzerLoadAmps : Real = 0.150 { doc /* ALM-7 */ }
    }

    package WorkedCases {
        doc /* The tables of section 7. */

        package WakeHoldCases {
            doc /* AN-1. Expected: 6.2, 7.0, 7.9, 12.4 and 2.7 s; worst case 2.6 s at 11.5 V, 2.4 s after a 0.1 s press and 1.3 s at 7 V. */
            attribute atMaxThreshold : Real = WakeHoldTime(wakeBleedOhms, wakeCapacitorFarads, wakeStartVolts, q2ThresholdMaxVolts);
            attribute atSourceValue : Real = WakeHoldTime(wakeBleedOhms, wakeCapacitorFarads, wakeStartVolts, 2.55);
            attribute atTypicalThreshold : Real = WakeHoldTime(wakeBleedOhms, wakeCapacitorFarads, wakeStartVolts, q2ThresholdTypicalVolts);
            attribute atMinThreshold : Real = WakeHoldTime(wakeBleedOhms, wakeCapacitorFarads, wakeStartVolts, q2ThresholdMinVolts);
            attribute worstCase : Real = WakeHoldTimeWithLeakage(wakeBleedOhms, 0.8 * wakeCapacitorFarads, wakeStartVolts, q2ThresholdMaxVolts, zenerLeakageAmps);
            attribute worstCaseAtMinSupply : Real = WakeHoldTimeWithLeakage(wakeBleedOhms, 0.8 * wakeCapacitorFarads, WakeStartVoltage(minSupplyVolts, wakeSeriesOhms, wakeBleedOhms), q2ThresholdMaxVolts, zenerLeakageAmps);
            attribute shortPressVolts : Real = WakeVoltageAfterPress(WakeStartVoltage(minSupplyVolts, wakeSeriesOhms, wakeBleedOhms), minPressSeconds, 0.8 * wakeCapacitorFarads, wakeSeriesOhms, wakeBleedOhms);
            attribute worstCaseShortPress : Real = WakeHoldTimeWithLeakage(wakeBleedOhms, 0.8 * wakeCapacitorFarads, shortPressVolts, q2ThresholdMaxVolts, zenerLeakageAmps);
            attribute worstCaseAtDip : Real = WakeHoldTimeWithLeakage(wakeBleedOhms, 0.8 * wakeCapacitorFarads, WakeStartVoltage(dipVolts, wakeSeriesOhms, wakeBleedOhms), q2ThresholdMaxVolts, zenerLeakageAmps);
        }

        package PulseFrequencyCases {
            doc /* AN-2. Expected: 67.5, 400 and 450 Hz at the simulator default of 3 pulses per rev; 900 Hz at 6; rounding error up to 0.7 %. */
            attribute idleAtThree : Real = PulseFrequency(1350.0, 3.0);
            attribute at8000RpmAtThree : Real = PulseFrequency(8000.0, 3.0);
            attribute topAtThree : Real = PulseFrequency(9000.0, 3.0);
            attribute topAtSix : Real = PulseFrequency(9000.0, 6.0);
            attribute idleRoundingError : Real = 0.5 / PulseFrequency(1350.0, 3.0);
        }

        package PullupCases {
            doc /* AN-3. 0 ohm is full for both senders; the open circuit reads as low. */
            attribute fuelFullLimit : Real = PullupVoltage(3.3, 1000.0, 8.0);
            attribute fuelMiddle : Real = PullupVoltage(3.3, 1000.0, 400.0);
            attribute fuelEmptyLow : Real = PullupVoltage(3.3, 1000.0, 757.0);
            attribute fuelEmptyNominal : Real = PullupVoltage(3.3, 1000.0, 780.0);
            attribute fuelEmptyHigh : Real = PullupVoltage(3.3, 1000.0, 803.0);
            attribute oilFullLimit : Real = PullupVoltage(3.3, 1000.0, 3.0);
            attribute oilMidMin : Real = PullupVoltage(3.3, 1000.0, 97.0);
            attribute oilMidMax : Real = PullupVoltage(3.3, 1000.0, 103.0);
            attribute oilLowMin : Real = PullupVoltage(3.3, 1000.0, 292.0);
            attribute oilLowMax : Real = PullupVoltage(3.3, 1000.0, 308.0);
        }

        package BatterySenseCases {
            doc /* AN-4. Expected with the drop: 1.947, 2.140, 2.456 V. Without: 2.018, 2.211, 2.526 V. */
            attribute lowNoDrop : Real = BatterySense(11.5, 0.0);
            attribute restingNoDrop : Real = BatterySense(12.6, 0.0);
            attribute chargingNoDrop : Real = BatterySense(14.4, 0.0);
            attribute lowWithDrop : Real = BatterySense(11.5, 0.4);
            attribute restingWithDrop : Real = BatterySense(12.6, 0.4);
            attribute chargingWithDrop : Real = BatterySense(14.4, 0.4);
            attribute resistorErrorVolts : Real = BatterySenseError(12.6, -0.01, 0.01);
        }

        package ThermistorCases {
            doc /* AN-5. Expected: 2.54, 1.65, 0.37, 0.22 V. */
            attribute iceWater : Real = ThermistorVoltage(0.0);
            attribute roomTemperature : Real = ThermistorVoltage(25.0);
            attribute hot : Real = ThermistorVoltage(80.0);
            attribute boilingWater : Real = ThermistorVoltage(99.5);
        }

        package TachResistorCases {
            doc /* AN-6. Expected: 0.007, 0.053, 0.50, 0.68 W; 0.34 W pulsed; 1.2 mA and 56 % in the weak-signal case. */
            attribute powerAt5V : Real = TachResistorPower(5.0, tachResistorOhms);
            attribute powerAt12V : Real = TachResistorPower(12.0, tachResistorOhms);
            attribute powerAt34V4 : Real = TachResistorPower(34.4, tachResistorOhms);
            attribute powerAt40V : Real = TachResistorPower(maxTachVolts, tachResistorOhms);
            attribute pulsedPowerAt40V : Real = 0.5 * TachResistorPower(maxTachVolts, tachResistorOhms);
            attribute levelAtRating : Real = TachLevelAtPower(tachResistorRatingWatts, tachResistorOhms);
            attribute weakLedAmps : Real = TachLedCurrent(5.0, tachResistorOhms + simulatorPullupOhms);
            attribute neededOutputAmps : Real = (3.3 - 0.2) / 4700.0;
            attribute neededTransferRatio : Real = neededOutputAmps / weakLedAmps;
        }

        package OffStateCases {
            doc /* AN-7. Expected: 0.088 Ah, 0.46 % of the battery, about 108 years. */
            attribute sixMonthsAmpHours : Real = OffStateDrain(maxOffCurrentAmps, 4380.0);
            attribute sixMonthsPercent : Real = 100.0 * sixMonthsAmpHours / batteryCapacityAmpHours;
            attribute yearsToEmpty : Real = batteryCapacityAmpHours / OffStateDrain(maxOffCurrentAmps, 8760.0);
        }

        package GateCases {
            doc /* AN-8. Expected: -11.1, -14.2, -6.0, -7.0 V; U1 sees 6.6 V at the dip. */
            attribute resting : Real = GateVoltage(12.6, gateSourceOhms, gateSeriesOhms);
            attribute overcharge : Real = GateVoltage(maxSupplyVolts, gateSourceOhms, gateSeriesOhms);
            attribute dip : Real = GateVoltage(dipVolts, gateSourceOhms, gateSeriesOhms);
            attribute sourceCranking : Real = GateVoltage(8.1, gateSourceOhms, gateSeriesOhms);
            attribute regulatorInputAtDip : Real = dipVolts - 0.4;
        }

        package TachRestCases {
            doc /* AN-9. Expected: jumps 0.29, 0.39, 0.82 and 1.12 V; simulator rest 8.6 and 3.8 V; held at 5.7, 4.5, 2.6 and 1.5 V. */
            attribute highCouplingFarads : Real = 1.1 * tachCouplingFarads;
            attribute lowWakeFarads : Real = 0.8 * wakeCapacitorFarads;
            attribute simulatorRest12V : Real = SimulatorRestVoltage(12.0, simulatorPullupOhms, tachResistorOhms);
            attribute simulatorRest5V : Real = SimulatorRestVoltage(5.0, simulatorPullupOhms, tachResistorOhms);
            attribute weakPeak : Real = SimulatorRestVoltage(12.0, 3900.0, tachResistorOhms);
            attribute jumpAtZero : Real = TachLineRestLevel(0.0, highCouplingFarads, lowWakeFarads);
            attribute jumpAtSimulator12V : Real = TachLineRestLevel(simulatorRest12V, highCouplingFarads, lowWakeFarads);
            attribute jumpAtSimulator5V : Real = TachLineRestLevel(simulatorRest5V, highCouplingFarads, lowWakeFarads);
            attribute jumpNominal : Real = TachLineRestLevel(maxRestLevelVolts, tachCouplingFarads, wakeCapacitorFarads);
            attribute jumpAtMaxRestLevel : Real = TachLineRestLevel(maxRestLevelVolts, highCouplingFarads, lowWakeFarads);
            attribute jumpNominalAt40V : Real = TachLineRestLevel(maxTachVolts, tachCouplingFarads, wakeCapacitorFarads);
            attribute jumpAt40V : Real = TachLineRestLevel(maxTachVolts, highCouplingFarads, lowWakeFarads);
            attribute heldAt12V : Real = TachPumpVoltage(simulatorRest12V - driverLowVolts, 67.5, tachCouplingFarads, wakeBleedOhms);
            attribute heldAt12VOnePulse : Real = TachPumpVoltage(simulatorRest12V - driverLowVolts, 22.5, tachCouplingFarads, wakeBleedOhms);
            attribute heldAtWeakPeak : Real = TachPumpVoltage(weakPeak - driverLowVolts, 67.5, tachCouplingFarads, wakeBleedOhms);
            attribute heldAtSimulator5V : Real = TachPumpVoltage(simulatorRest5V - driverLowVolts, 67.5, tachCouplingFarads, wakeBleedOhms);
        }

        package BuzzerCases {
            doc /* AN-10. Expected: 2.6 mA and a gain of 58. */
            attribute baseAmps : Real = BuzzerBaseDrive(3.3, buzzerBaseOhms);
            attribute neededGain : Real = buzzerLoadAmps / baseAmps;
        }

        package SoakCases {
            doc /* AN-11. Next start 166 s, engine stop 75.1 s. WAKE has discharged long before, so it adds no time. Expected margin: about 31 s, and 21 s with the slowest shutoff. */
            attribute nominalMargin : Real = SoakCycleMargin(166.0, 75.1, shutoffDelaySeconds, 0.0);
            attribute worstCaseMargin : Real = SoakCycleMargin(166.0, 75.1, shutoffDelaySeconds + shutoffToleranceSeconds, 0.0);
        }

        package SensorSupplyCases {
            doc /* OI-10. U4 loses regulation below a 12.4 V battery. */
            attribute atRestingBattery : Real = SensorSupplyVoltage(12.6, sensorSupplyHeadroomVolts);
            attribute atMinBattery : Real = SensorSupplyVoltage(12.0, sensorSupplyHeadroomVolts);
            attribute atMinSupply : Real = SensorSupplyVoltage(minSupplyVolts, sensorSupplyHeadroomVolts);
        }
    }

    package DesignChecks {
        doc /* Limits applied to the design as drawn. Each evaluates to true or false; a false one is a known design problem, not a modeling error, so none is asserted. */

        constraint worstCaseHoldBeatsDeadline {
            doc /* Firmware has time to raise HOLD: 5 V up (PWR-1) plus the HOLD deadline (PWR-3). */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            WakeHoldCases::worstCaseShortPress > maxRiseSeconds + holdDeadlineSeconds
        }
        constraint worstCaseHoldMeetsMinimum {
            doc /* PWR-4. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            WakeHoldCases::worstCaseShortPress >= minHoldSeconds
        }
        constraint simulatorRoundingWithinBudget {
            doc /* SNS-1 at 1,350 rpm and 3 pulses per rev; most of the budget is used. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            PulseFrequencyCases::idleRoundingError <= maxTachError
        }
        constraint schematicOilDecodeMatchesManual {
            doc /* The schematic calls 0 ohm full since Rev B. The manual allows 3 ohm at most for full (SNS-10). */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            0.0 <= fullOilMaxOhms
        }
        constraint latchReleasesWithLineAtZero {
            doc /* PWR-8 at 0 V. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachRestCases::jumpAtZero < q2ThresholdMinVolts
        }
        constraint latchReleasesOnSimulator12V {
            doc /* Simulator stopped and resting high, 12 V setting. Compared with the lowest Q2 threshold. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachRestCases::jumpAtSimulator12V < q2ThresholdMinVolts
        }
        constraint latchReleasesOnSimulator5V {
            doc /* Simulator stopped and resting high, 5 V setting. Compared with the lowest Q2 threshold. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachRestCases::jumpAtSimulator5V < q2ThresholdMinVolts
        }
        constraint latchReleasesAtMaxRestLevel {
            doc /* PWR-8 at 14.4 V, worst-case capacitors and Q2. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachRestCases::jumpAtMaxRestLevel < q2ThresholdMinVolts
        }
        constraint tachHoldsLatchAtIdle {
            doc /* PWR-5 on the simulator 12 V setting, against the highest Q2 threshold. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachRestCases::heldAt12V > q2ThresholdMaxVolts
        }
        constraint tachHoldsLatchAtOnePulsePerRev {
            doc /* PWR-5 at 12 V if the CDI gives only one pulse per rev. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachRestCases::heldAt12VOnePulse > q2ThresholdMaxVolts
        }
        constraint weakTachHoldsLatch {
            doc /* PWR-5 with 5 V pulses, against the highest Q2 threshold. Passes for a typical Q2. */
            @DesignCheck { expected = ExpectedResultKind::fails; openItemId = "OI-19"; }
            TachRestCases::heldAtWeakPeak > q2ThresholdMaxVolts
        }
        constraint r7RatingAt12V {
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachResistorCases::powerAt12V <= tachResistorRatingWatts
        }
        constraint r7RatingAt40V {
            doc /* SNS-2 upper limit, steady level or an AC square wave. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachResistorCases::powerAt40V <= tachResistorRatingWatts
        }
        constraint r7RatingAt40VPulsed {
            doc /* 0 to 40 V pulses at half duty. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            TachResistorCases::pulsedPowerAt40V <= tachResistorRatingWatts
        }
        constraint weakTachSignalSwitchesOpto {
            doc /* Transfer ratio needed on the simulator 5 V setting against the guaranteed one. */
            @DesignCheck { expected = ExpectedResultKind::fails; openItemId = "OI-9"; }
            TachResistorCases::neededTransferRatio <= optoGuaranteedRatio
        }
        constraint uncorrectedDiodeDropWithinLimit {
            doc /* SNS-12 with the source formula, which leaves out the D1 drop. */
            @DesignCheck { expected = ExpectedResultKind::fails; openItemId = "OI-4"; }
            0.4 <= maxBatteryErrorVolts
        }
        constraint uncalibratedDividerWithinLimit {
            doc /* SNS-12 with 1 % resistors and no gain calibration. */
            @DesignCheck { expected = ExpectedResultKind::fails; openItemId = "OI-4"; }
            Magnitude(BatterySenseCases::resistorErrorVolts) <= maxBatteryErrorVolts
        }
        constraint gateInsideClampAtMaxSupply {
            doc /* Q1 gate at 16 V. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            Magnitude(GateCases::overcharge) <= gateClampVolts
        }
        constraint gateDrivenAtDip {
            doc /* Q1 stays on during the PWR-10 dip. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            Magnitude(GateCases::dip) > q1ThresholdMaxVolts
        }
        constraint regulatorInputAtDip {
            doc /* U1 input during the PWR-10 dip; 0.6 V of margin. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            GateCases::regulatorInputAtDip >= regulatorMinInputVolts
        }
        constraint buzzerSwitchFullySaturated {
            doc /* Gain rule of thumb at 150 mA. Failing means a higher drop across Q4, not that ALM-7 is missed. */
            @DesignCheck { expected = ExpectedResultKind::fails; openItemId = "OI-8"; }
            BuzzerCases::neededGain <= saturationGain
        }
        constraint soakCycleFits {
            doc /* Dash off before the next simulated start, worst case. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            SoakCases::worstCaseMargin > 0.0
        }
        constraint paddleSupplyAtRestingBattery {
            doc /* SNS-5 at 12.6 V. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            SensorSupplyCases::atRestingBattery >= minPaddleSupplyVolts
        }
        constraint paddleSupplyAtMinBattery {
            doc /* SNS-5 at 12 V, the lowest battery voltage it covers. */
            @DesignCheck { expected = ExpectedResultKind::passes; }
            SensorSupplyCases::atMinBattery >= minPaddleSupplyVolts
        }

        #affectedBy dependency from weakTachHoldsLatch to 'OI-19';
        #affectedBy dependency from weakTachSignalSwitchesOpto to 'OI-9';
        #affectedBy dependency from uncorrectedDiodeDropWithinLimit to 'OI-4';
        #affectedBy dependency from uncalibratedDividerWithinLimit to 'OI-4';
        #affectedBy dependency from buzzerSwitchFullySaturated to 'OI-8';
        #affectedBy dependency from paddleSupplyAtMinBattery to 'OI-10';
    }

    package AnalysisEvidence {
        doc /* Requirements whose verification method includes analysis. */
        #evidenceFor dependency from WakeHoldTime to minimumWakeHold;
        #evidenceFor dependency from GateVoltage to crankingDip;
        #evidenceFor dependency from TachResistorPower to tachAmplitude;
        #evidenceFor dependency from BuzzerBaseDrive to buzzerDrive;
        #evidenceFor dependency from TachLineRestLevel to shutoffAnyTachLevel;
    }
}
