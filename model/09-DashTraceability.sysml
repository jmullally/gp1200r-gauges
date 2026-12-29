package DashTraceability {
    doc
    /*
     * Links each requirement to the design element meant to meet it.
     *
     * A satisfy link states design intent. The dash is not built, so none is proven until its
     * verification case passes. Open items in DashRequirements list the known risks.
     * PWR-8 is the one requirement that the design as drawn is known not to meet.
     */

    private import DashRequirements::*;
    private import DashContext::*;
    private import DashParts::*;

    package Satisfaction {
        doc /* The dash against each requirement. */

        // Power
        satisfy startWake by operationalContext.dash;
        satisfy buttonWake by operationalContext.dash;
        satisfy firmwareHold by operationalContext.dash;
        satisfy minimumWakeHold by operationalContext.dash;
        satisfy engineKeepsPower by operationalContext.dash;
        satisfy afterRideShutoff by operationalContext.dash;
        satisfy offStateCurrent by operationalContext.dash;
        assert not satisfy shutoffAnyTachLevel by operationalContext.dash; // OI-2: a steady tach level holds the latch on.
        satisfy supplyRange by operationalContext.dash;
        satisfy crankingDip by operationalContext.dash;
        satisfy reversePolarity by operationalContext.dash;
        satisfy surgeClamp by operationalContext.dash;
        satisfy inputFusing by operationalContext.dash;
        satisfy lowBatteryShutoff by operationalContext.dash;
        satisfy hangRelease by operationalContext.dash;
        satisfy buttonWakeShutoff by operationalContext.dash;

        // Sensing
        satisfy tachAccuracy by operationalContext.dash;
        satisfy tachAmplitude by operationalContext.dash;
        satisfy tachPulsesPerRev by operationalContext.dash;
        satisfy paddleSpeed by operationalContext.dash;
        satisfy paddleSupply by operationalContext.dash;
        satisfy paddleAutoCal by operationalContext.dash;
        satisfy gpsSpeed by operationalContext.dash;
        satisfy fuelLevel by operationalContext.dash;
        satisfy fuelSmoothing by operationalContext.dash;
        satisfy oilLevelDecode by operationalContext.dash;
        satisfy oilSensorOpenIsLow by operationalContext.dash;
        satisfy batteryVoltage by operationalContext.dash;
        satisfy waterTemperature by operationalContext.dash;
        satisfy warningLineSensing by operationalContext.dash;
        satisfy optoIsolation by operationalContext.dash;

        // Alarms
        satisfy overheat2Alert by operationalContext.dash;
        satisfy overheat1Warning by operationalContext.dash;
        satisfy exhaustWarning by operationalContext.dash;
        satisfy lowOilWarning by operationalContext.dash;
        satisfy lowFuelWarning by operationalContext.dash;
        satisfy warningGating by operationalContext.dash;
        satisfy buzzerDrive by operationalContext.dash;

        // Display
        satisfy sunlightReadability by operationalContext.dash;
        satisfy speedReadout by operationalContext.dash;
        satisfy noLockIndication by operationalContext.dash;
        satisfy perimeterTach by operationalContext.dash;
        satisfy tachColorZones by operationalContext.dash;
        satisfy fuelReadout by operationalContext.dash;
        satisfy oilReadout by operationalContext.dash;
        satisfy batteryReadout by operationalContext.dash;
        satisfy waterTempReadout by operationalContext.dash;
        satisfy engineHoursReadout by operationalContext.dash;
        satisfy tripAndTopSpeed by operationalContext.dash;
        satisfy rideSummary by operationalContext.dash;
        satisfy buttonWakeScreen by operationalContext.dash;
        satisfy screenChange by operationalContext.dash;

        // Data
        satisfy persistTotals by operationalContext.dash;
        satisfy tripReset by operationalContext.dash;
        satisfy keepLastRide by operationalContext.dash;
        satisfy gpxExport by operationalContext.dash;
        satisfy leanAngle by operationalContext.dash;
        satisfy gForce by operationalContext.dash;

        // Environment
        satisfy sprayResistance by operationalContext.dash;
        satisfy noFogging by operationalContext.dash;
        satisfy heatInSun by operationalContext.dash;
        satisfy ignitionNoise by operationalContext.dash;

        // Constraints
        satisfy stockConnectors by operationalContext.dash;
        satisfy perfboardBuild by operationalContext.dash;
        satisfy benchTestable by benchContext.dash;
        satisfy simpleTestEquipment by operationalContext.dash; // Met by the verification plan; no part is responsible.
        satisfy displayModule by operationalContext.dash;
    }

    package Allocation {
        doc /* The parts and firmware functions responsible for each requirement. */

        // Power
        allocate startWake to operationalContext.dash.interfaceBoard.powerSection.startWake;
        allocate startWake to operationalContext.dash.interfaceBoard.powerSection.powerSwitch;
        allocate buttonWake to operationalContext.dash.modeButton;
        allocate buttonWake to operationalContext.dash.interfaceBoard.powerSection.buttonWake;
        allocate buttonWake to operationalContext.dash.interfaceBoard.powerSection.powerSwitch;
        allocate firmwareHold to operationalContext.dash.qualia.dashFirmware.managePower;
        allocate firmwareHold to operationalContext.dash.interfaceBoard.powerSection.holdSwitch;
        allocate minimumWakeHold to operationalContext.dash.interfaceBoard.powerSection.wakeCapacitor;
        allocate minimumWakeHold to operationalContext.dash.interfaceBoard.powerSection.wakeBleed;
        allocate engineKeepsPower to operationalContext.dash.interfaceBoard.powerSection.tachWake;
        allocate afterRideShutoff to operationalContext.dash.qualia.dashFirmware.managePower;
        allocate afterRideShutoff to operationalContext.dash.qualia.dashFirmware.operation;
        allocate offStateCurrent to operationalContext.dash.interfaceBoard.powerSection;
        allocate shutoffAnyTachLevel to operationalContext.dash.interfaceBoard.powerSection.tachWake;
        allocate shutoffAnyTachLevel to operationalContext.dash.interfaceBoard.powerSection.wakeSwitch;
        allocate supplyRange to operationalContext.dash.interfaceBoard.powerSection;
        allocate crankingDip to operationalContext.dash.interfaceBoard.powerSection;
        allocate crankingDip to operationalContext.dash.qualia.dashFirmware.persistTotals;
        allocate reversePolarity to operationalContext.dash.interfaceBoard.powerSection.reverseDiode;
        allocate reversePolarity to operationalContext.dash.interfaceBoard.buzzerSection;
        allocate surgeClamp to operationalContext.dash.interfaceBoard.powerSection.surgeClamp;
        allocate inputFusing to operationalContext.dash.interfaceBoard.powerSection.inputFuse;
        allocate lowBatteryShutoff to operationalContext.dash.qualia.dashFirmware.managePower;
        allocate lowBatteryShutoff to operationalContext.dash.interfaceBoard.analogSection.batteryDivider;
        allocate hangRelease to operationalContext.dash.qualia.dashFirmware.superviseFirmware;
        allocate buttonWakeShutoff to operationalContext.dash.qualia.dashFirmware.managePower;
        allocate buttonWakeShutoff to operationalContext.dash.qualia.dashFirmware.operation;

        // Sensing
        allocate tachAccuracy to operationalContext.dash.qualia.dashFirmware.measureEngineSpeed;
        allocate tachAccuracy to operationalContext.dash.interfaceBoard.pulseSection.pulseShaper;
        allocate tachAmplitude to operationalContext.dash.interfaceBoard.pulseSection.tachOpto;
        allocate tachAmplitude to operationalContext.dash.interfaceBoard.pulseSection.tachResistor;
        allocate tachPulsesPerRev to operationalContext.dash.qualia.dashFirmware.measureEngineSpeed;
        allocate paddleSpeed to operationalContext.dash.qualia.dashFirmware.measurePaddleSpeed;
        allocate paddleSpeed to operationalContext.dash.interfaceBoard.pulseSection.paddleOpto;
        allocate paddleSupply to operationalContext.dash.interfaceBoard.pulseSection.sensorSupply;
        allocate paddleAutoCal to operationalContext.dash.qualia.dashFirmware.learnPaddleFactor;
        allocate gpsSpeed to operationalContext.dash.gpsReceiver;
        allocate gpsSpeed to operationalContext.dash.qualia.dashFirmware.readGps;
        allocate fuelLevel to operationalContext.dash.interfaceBoard.analogSection.fuelPullup;
        allocate fuelLevel to operationalContext.dash.interfaceBoard.analogSection.adc;
        allocate fuelLevel to operationalContext.dash.qualia.dashFirmware.readAnalogInputs;
        allocate fuelSmoothing to operationalContext.dash.qualia.dashFirmware.readAnalogInputs;
        allocate oilLevelDecode to operationalContext.dash.interfaceBoard.analogSection.oilPullup;
        allocate oilLevelDecode to operationalContext.dash.interfaceBoard.analogSection.adc;
        allocate oilLevelDecode to operationalContext.dash.qualia.dashFirmware.readAnalogInputs;
        allocate oilSensorOpenIsLow to operationalContext.dash.interfaceBoard.analogSection.oilPullup;
        allocate oilSensorOpenIsLow to operationalContext.dash.qualia.dashFirmware.readAnalogInputs;
        allocate batteryVoltage to operationalContext.dash.interfaceBoard.analogSection.batteryDivider;
        allocate batteryVoltage to operationalContext.dash.interfaceBoard.analogSection.adc;
        allocate batteryVoltage to operationalContext.dash.qualia.dashFirmware.readAnalogInputs;
        allocate waterTemperature to operationalContext.dash.waterTempProbe;
        allocate waterTemperature to operationalContext.dash.interfaceBoard.analogSection.adc;
        allocate waterTemperature to operationalContext.dash.qualia.dashFirmware.readAnalogInputs;
        allocate warningLineSensing to operationalContext.dash.interfaceBoard.switchSection.oh1Opto;
        allocate warningLineSensing to operationalContext.dash.interfaceBoard.switchSection.oh2Opto;
        allocate warningLineSensing to operationalContext.dash.interfaceBoard.switchSection.exhOpto;
        allocate warningLineSensing to operationalContext.dash.qualia.dashFirmware.readSwitchInputs;
        allocate optoIsolation to operationalContext.dash.interfaceBoard.pulseSection.tachOpto;
        allocate optoIsolation to operationalContext.dash.interfaceBoard.pulseSection.paddleOpto;
        allocate optoIsolation to operationalContext.dash.interfaceBoard.switchSection;

        // Alarms
        allocate overheat2Alert to operationalContext.dash.qualia.dashFirmware.evaluateAlarms;
        allocate overheat2Alert to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate overheat2Alert to operationalContext.dash.qualia.dashFirmware.driveBuzzer;
        allocate overheat1Warning to operationalContext.dash.qualia.dashFirmware.evaluateAlarms;
        allocate overheat1Warning to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate overheat1Warning to operationalContext.dash.qualia.dashFirmware.driveBuzzer;
        allocate exhaustWarning to operationalContext.dash.qualia.dashFirmware.evaluateAlarms;
        allocate exhaustWarning to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate exhaustWarning to operationalContext.dash.qualia.dashFirmware.driveBuzzer;
        allocate lowOilWarning to operationalContext.dash.qualia.dashFirmware.evaluateAlarms;
        allocate lowOilWarning to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate lowOilWarning to operationalContext.dash.qualia.dashFirmware.driveBuzzer;
        allocate lowFuelWarning to operationalContext.dash.qualia.dashFirmware.evaluateAlarms;
        allocate lowFuelWarning to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate lowFuelWarning to operationalContext.dash.qualia.dashFirmware.driveBuzzer;
        allocate warningGating to operationalContext.dash.qualia.dashFirmware.evaluateAlarms;
        allocate buzzerDrive to operationalContext.dash.interfaceBoard.buzzerSection.buzzerSwitch;

        // Display
        allocate sunlightReadability to operationalContext.dash.roundDisplay;
        allocate sunlightReadability to operationalContext.dash.housing.displayWindow;
        allocate speedReadout to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate noLockIndication to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate perimeterTach to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate tachColorZones to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate fuelReadout to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate oilReadout to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate batteryReadout to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate waterTempReadout to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate engineHoursReadout to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate engineHoursReadout to operationalContext.dash.qualia.dashFirmware.accumulateTotals;
        allocate tripAndTopSpeed to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate tripAndTopSpeed to operationalContext.dash.qualia.dashFirmware.accumulateTotals;
        allocate rideSummary to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate rideSummary to operationalContext.dash.qualia.dashFirmware.operation;
        allocate buttonWakeScreen to operationalContext.dash.qualia.dashFirmware.renderDisplay;
        allocate buttonWakeScreen to operationalContext.dash.qualia.dashFirmware.operation;
        allocate screenChange to operationalContext.dash.modeButton;
        allocate screenChange to operationalContext.dash.qualia.dashFirmware.handleButtons;
        allocate screenChange to operationalContext.dash.qualia.dashFirmware.renderDisplay;

        // Data
        allocate persistTotals to operationalContext.dash.qualia.dashFirmware.persistTotals;
        allocate tripReset to operationalContext.dash.tripButton;
        allocate tripReset to operationalContext.dash.qualia.dashFirmware.handleButtons;
        allocate tripReset to operationalContext.dash.qualia.dashFirmware.accumulateTotals;
        allocate keepLastRide to operationalContext.dash.qualia.dashFirmware.persistTotals;
        allocate gpxExport to operationalContext.dash.qualia.dashFirmware.logRide;
        allocate gpxExport to operationalContext.dash.qualia.dashFirmware.exportGpx;
        allocate leanAngle to operationalContext.dash.imu;
        allocate leanAngle to operationalContext.dash.qualia.dashFirmware.readImu;
        allocate gForce to operationalContext.dash.imu;
        allocate gForce to operationalContext.dash.qualia.dashFirmware.readImu;

        // Environment
        allocate sprayResistance to operationalContext.dash.housing;
        allocate noFogging to operationalContext.dash.housing;
        allocate heatInSun to operationalContext.dash.housing;
        allocate heatInSun to operationalContext.dash.roundDisplay;
        allocate ignitionNoise to operationalContext.dash.interfaceBoard.pulseSection;
        allocate ignitionNoise to operationalContext.dash.interfaceBoard.switchSection;
        allocate ignitionNoise to operationalContext.dash.interfaceBoard.powerSection;

        // Constraints
        allocate stockConnectors to operationalContext.dash.adapterHarness;
        allocate perfboardBuild to operationalContext.dash.interfaceBoard;
        allocate benchTestable to benchContext.skiSimulator;
        allocate displayModule to operationalContext.dash.qualia;
        allocate displayModule to operationalContext.dash.roundDisplay;
    }
}
