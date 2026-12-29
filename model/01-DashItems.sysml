package DashItems {
    doc /* Items that flow in and around the replacement dash (spec section 5.7), and the
         * metadata that marks values which are not measured facts.
         * Nothing here is measured: the interface board and firmware are not built. */

    private import ScalarValues::*;
    private import DashUnits::*;

    // ---- Value provenance ---------------------------------------------------

    enum def ValueStatusKind {
        doc /* Why a value must not be read as a measurement of a built dash. */
        enum designTarget { doc /* What the design aims for. */ }
        enum limit        { doc /* A bound that must be met, not an expected value. */ }
        enum calculated   { doc /* Result of an analysis in spec section 7. */ }
        enum nominal      { doc /* Rated or marked value of a chosen part, not checked. */ }
        enum datasheet    { doc /* General datasheet figure, not in the project sources. */ }
        enum proposed     { doc /* Suggested value awaiting owner agreement (P, PROP). */ }
        enum placeholder  { doc /* Stand-in used by the mockup or simulator. */ }
        enum assumption   { doc /* Assumed (A-n), to be confirmed. */ }
        enum tbd          { doc /* To be determined (TBD-n). */ }
        enum unmeasured   { doc /* Performance of the finished dash; no value until tested. */ }
    }

    metadata def ValueStatus {
        doc /* Marks a value's standing and the spec entry it comes from. */
        attribute kind : ValueStatusKind[1..*];
        attribute specRef : String;
    }

    // ---- Enumerations -------------------------------------------------------

    enum def OilLevelKind {
        doc /* Oil tank level. Decoded per SNS-10: 0 ohm is full, 300 ohm is low. */
        enum full;
        enum mid;
        enum low;
    }

    enum def BeepPatternKind {
        doc /* Buzzer patterns. Beep on and off times are TBD-6. */
        enum silent;
        enum intermittent;
        enum steady;
    }

    // ---- Electrical items ---------------------------------------------------

    item def ElectricPower {
        doc /* Power on a supply net: battery, V12P, V12SW, 10 V, 5 V or 3V3. */
        attribute voltage : ElectricPotentialDifferenceValue;
        attribute current : ElectricCurrentValue;
    }

    item def SwitchedVoltage {
        doc /* A line that is either active or not: the start wire or the buzzer low side. */
        attribute voltage : ElectricPotentialDifferenceValue;
        attribute isActive : Boolean;
    }

    item def PulseSignal {
        doc /* A pulse train: tach or paddle wheel. */
        attribute frequency : FrequencyValue;
        attribute amplitude : ElectricPotentialDifferenceValue {
            doc /* Peak line voltage. With no pulses (frequency 0), the resting level. */
        }
    }

    item def WarningSignal {
        doc /* One CDI warning line. The CDI pulls it to ground when active (A-2). */
        attribute isPulledLow : Boolean;
    }

    item def ResistanceSignal {
        doc /* A reading carried as resistance to ground: fuel, oil or water probe. */
        attribute resistance : ResistanceValue;
    }

    item def LogicSignal {
        doc /* A 3.3 V logic level: HOLD or the buzzer command. */
        attribute isHigh : Boolean;
    }

    item def I2cData {
        doc /* One transfer on the I2C bus. */
        attribute address : Natural { doc /* 7-bit device address. */ }
    }

    // ---- Information items --------------------------------------------------

    item def PixelData { doc /* Image data from the Qualia to the round display. */ }
    item def GnssSignal { doc /* Satellite signals received by the GPS module. */ }
    item def ButtonPress { doc /* One press of a button by the rider. */ }
    item def DisplayedInfo { doc /* What the rider sees on the display. */ }

    item def WarningSound {
        doc /* Sound made by the buzzer. */
        attribute isSteady : Boolean;
    }

    item def GpxFile { doc /* One recorded ride. The transfer method is TBD-9. */ }

    // ---- Software data ------------------------------------------------------

    item def RideTotals {
        doc /* Totals that survive a power cut (DAT-1), and the last ride (DAT-6). */
        attribute engineHours : DurationValue;
        attribute odometer : LengthValue;
        attribute trip : LengthValue;
        attribute lastRideTime : DurationValue;
        attribute lastRideDistance : LengthValue;
        attribute lastRideTopSpeed : SpeedValue;
    }

    item def SensorReadings {
        doc /* Current readings shared between the software functions. */
        attribute rpm : FrequencyValue {
            doc /* Crankshaft revolutions per unit time: 1 rpm is 1 [min^-1]. */
        }
        attribute gpsSpeed : SpeedValue;
        attribute paddleSpeed : SpeedValue;
        attribute fuelLevel : Real { doc /* Fraction of full, 0 to 1. */ }
        attribute oilLevel : OilLevelKind;
        attribute batteryVoltage : ElectricPotentialDifferenceValue;
        attribute waterTemperature : ThermodynamicTemperatureValue;
        attribute leanAngle : AngularMeasureValue;
        attribute gForce : AccelerationValue;
        attribute hasGpsLock : Boolean;
    }
}
