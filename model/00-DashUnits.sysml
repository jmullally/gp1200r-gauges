package DashUnits {
    doc /* Prefixed units the SI library package doesn't define. */
    private import ISQ::*;
    private import MeasurementReferences::*;
    public import SI::*;
    private import SIPrefixes::*;
    attribute <mA> milliampere : ElectricCurrentUnit { :>> unitConversion : ConversionByPrefix { :>> prefix = milli; :>> referenceUnit = A; } }
    attribute <'µA'> microampere : ElectricCurrentUnit { :>> unitConversion : ConversionByPrefix { :>> prefix = micro; :>> referenceUnit = A; } }
    attribute <'kΩ'> kilohm : ResistanceUnit { :>> unitConversion : ConversionByPrefix { :>> prefix = kilo; :>> referenceUnit = 'Ω'; } }
}
