module.exports = {
  title: "pimatic-maxcul device config schemas"
  MaxculShutterContact:{
    title: "Config options for the Maxcul ShutterContact"
    type: "object"
    properties: {
      deviceId:
        description: "ID of the Device in the MAX! Network"
        type: "string"
        default: "000000"
      groupId:
        description: "Group/Room id of the Device"
        type: "string"
        default: "00"
      guiShowConfigButton:
        description: "Show a button which when pressed, transfers the config to the device."
        type: "boolean"
        default: false
      pairIds:
        description: "List of paired Device"
        type: "array"
        default: []
        format: "table"
        items:
          type: "object"
          required: ["pairId"]
          properties:
            pairId:
              description: "Id of the pairing device"
              type:"string"
              required: true
            type:
              description: "Device type"
              type: "string"
              enum: ["HeatingThermostat","WallMountedThermostat"]
              required: true
    }
  },
  MaxculFakeShutterContact:{
    title: "Config options for the Maxcul ShutterContact"
    type: "object"
    properties: {
      deviceId:
        description: "Fake ID of the Device in the MAX! Network"
        type: "string"
        default: "111111"
      groupId:
        description: "Group/Room id of the Device"
        type: "string"
        default: "00"
      refContact:
        description: "The reference contact expression"
        type: "string"
        required: false
        default: ""
      pairIds:
        description: "List of paired Device"
        type: "array"
        default: []
        format: "table"
        items:
          type: "object"
          required: ["pairId"]
          properties:
            pairId:
              description: "Id of the pairing device"
              type:"string"
              required: true
            type:
              description: "Device type"
              type: "string"
              enum: ["HeatingThermostat","WallMountedThermostat"]
              required: true
    }
  },
  MaxculPushButton:{
    title: "Config options for the Maxcul PushButton"
    type: "object"
    properties: {
      deviceId:
        description: "ID of the Device in the MAX! Network"
        type: "string"
        default: "000000"
      groupId:
        description: "Group/Room id of the Device"
        type: "string"
        default: "00"
      guiShowConfigButton:
        description: "Show a button which which when pressed, transfers the config (eco Mode Settings etc.) to the device."
        type: "boolean"
        default: false
      pairIds:
        description: "List of paired Device"
        type: "array"
        default: []
        format: "table"
        items:
          type: "object"
          required: ["pairId"]
          properties:
            pairId:
              description: "Id of the pairing device"
              type:"string"
              required: true
            type:
              description: "Device type"
              type: "string"
              enum: ["HeatingThermostat","WallMountedThermostat"]
              required: true
    }
  },
  MaxculHeatingThermostat:{
    title: "Config options for the Maxcul HeatingThermostat"
    type: "object"
    extensions: ["xAttributeOptions"]
    properties: {
      deviceId:
        description: "ID of the Device in the MAX! Network"
        type: "string"
        default: "000000"
      groupId:
        description: "Group/Room id of the Device"
        type: "string"
        default: "00"
      pairIds:
        description: "List of paired Device"
        type: "array"
        default: []
        format: "table"
        items:
          type: "object"
          required: ["pairId"]
          properties:
            pairId:
              description: "Id of the pairing device"
              type:"string"
              required: true
            type:
              description: "Device type"
              type: "string"
              enum: ["WallMountedThermostat","ShutterContact"]
              required: true
      comfyTemp:
        description: "The defined comfort mode temperature"
        type: "number"
        default: 21
      ecoTemp:
        description: "The defined eco mode temperature"
        type: "number"
        default: 17
      guiShowModeControl:
        description: "Show the mode buttons in the gui"
        type: "boolean"
        default: true
      guiShowPresetControl:
        description: "Show the preset temperatures in the gui"
        type: "boolean"
        default: true
      guiShowTemperatureInput:
        description: "Show the temperature input spinbox in the gui"
        type: "boolean"
        default: true
      guiShowValvePosition:
        description: "Show the valve position in the gui"
        type: "boolean"
        default: false
      guiShowMeasuredTemperature:
        description: "Show the measured temperature in the gui"
        type: "boolean"
        default: true
      guiShowBatteryState:
        description: "Show the battery state in the gui"
        type: "boolean"
        default: true
      guiShowConfigButton:
        description: "Show a button which which when pressed, transfers the config (eco Mode Settings etc.) to the device."
        type: "boolean"
        default: false
      minimumTemperature:
        description: "The defined minimum temperature that can be set ON THE DEVICE ITSELF"
        type: "number"
        default: 4.5
      maximumTemperature:
        description: "The defined maximum temperature that can be set ON THE DEVICE ITSELF"
        type: "number"
        default: 30.5
      measurementOffset:
        description: "The defined measurement offset"
        type: "number"
        default: 0
      windowOpenTime:
        description: "The defined time for the window open mode"
        type: "number"
        default: 30
      windowOpenTemperature:
        description: "The defined window open temperature mode temperature"
        type: "number"
        default: 4.5
      weekProfile:
        description: """Week program the TRV follows in auto mode. One entry per day as
          temp,HH:MM,temp,HH:MM,...,temp: each temperature applies until the time after it,
          the last one until 24:00 (e.g. "17,06:00,21,22:00,17"). Up to 13 switch points;
          up to 7 fit in one radio packet. "all" is used for every day without its own
          entry: {"all": "13.5"} holds 13.5 all week, which neutralises an old program.
          Empty days are not sent. Sent only by the transferWeekProfileToDevice /
          transferWeekProfileDayToDevice actions."""
        type: "object"
        default: {}
        properties:
          all: {type: "string", default: ""}
          sat: {type: "string", default: ""}
          sun: {type: "string", default: ""}
          mon: {type: "string", default: ""}
          tue: {type: "string", default: ""}
          wed: {type: "string", default: ""}
          thu: {type: "string", default: ""}
          fri: {type: "string", default: ""}
      boostDuration:
        description: "Boost duration in minutes. Sent by transferValveConfigToDevice."
        type: "number"
        enum: [0, 5, 10, 15, 20, 25, 30, 60]
        default: 5
      boostValvePosition:
        description: "Valve opening during boost, in % (5 % steps). Sent by transferValveConfigToDevice."
        type: "number"
        default: 80
      decalcificationDay:
        description: "Day of the weekly descaling run. Sent by transferValveConfigToDevice."
        type: "string"
        enum: ["Sat", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri"]
        default: "Sat"
      decalcificationHour:
        description: "Hour (0-23) of the weekly descaling run. Sent by transferValveConfigToDevice."
        type: "number"
        default: 12
      maxValveSetting:
        description: "Maximum valve opening in %. Sent by transferValveConfigToDevice."
        type: "number"
        default: 100
      valveOffset:
        description: "Valve offset in %. Sent by transferValveConfigToDevice."
        type: "number"
        default: 0
    }
  },
  MaxculWallThermostat:{
    title: "Config options for the Maxcul WallThermostat"
    type: "object"
    extensions: ["xAttributeOptions"]
    properties: {
      deviceId:
        description: "ID of the Device in the MAX! Network"
        type: "string"
        default: "000000"
      groupId:
        description: "Group/Room id of the Device"
        type: "string"
        default: "00"
      pairIds:
        description: "List of paired Device"
        type: "array"
        default: []
        format: "table"
        items:
          type: "object"
          required: ["pairId"]
          properties:
            pairId:
              description: "Id of the pairing device"
              type:"string"
              required: true
            type:
              description: "Device type"
              type: "string"
              enum: ["HeatingThermostat","ShutterContact"]
              required: true
      comfyTemp:
        description: "The defined comfort mode temperature"
        type: "number"
        default: 21
      ecoTemp:
        description: "The defined eco mode temperature"
        type: "number"
        default: 17
      guiShowModeControl:
        description: "Show the mode buttons in the gui"
        type: "boolean"
        default: true
      guiShowPresetControl:
        description: "Show the preset temperatures in the gui"
        type: "boolean"
        default: true
      guiShowTemperatureInput:
        description: "Show the temperature input spinbox in the gui"
        type: "boolean"
        default: true
      guiShowMeasuredTemperature:
        description: "Show the measured temperature in the gui"
        type: "boolean"
        default: true
      guiShowBatteryState:
        description: "Show the battery state in the gui"
        type: "boolean"
        default: true
      guiShowConfigButton:
        description: "Show a button which which when pressed, transfers the config (eco Mode Settings etc.) to the device."
        type: "boolean"
        default: false
      minimumTemperature:
        description: "The defined minimum temperature that can be set ON THE DEVICE ITSELF"
        type: "number"
        default: 4.5
      maximumTemperature:
        description: "The defined maximum temperature that can be set ON THE DEVICE ITSELF"
        type: "number"
        default: 30.5
      measurementOffset:
        description: "The defined measurement offset"
        type: "number"
        default: 0
      windowOpenTemperature:
        description: "The defined window open temperature mode temperature"
        type: "number"
        default: 4.5
    }
  },
  MaxculFakeWallThermostat:{
    title: "Config options for the Maxcul WallThermostat"
    type: "object"
    extensions: ["xAttributeOptions"]
    properties: {
      deviceId:
        description: "ID of the Device in the MAX! Network"
        type: "string"
        default: "222222"
      groupId:
        description: "Group/Room id of the Device"
        type: "string"
        default: "00"
      pairIds:
        description: "List of paired Device"
        type: "array"
        default: []
        format: "table"
        items:
          type: "object"
          required: ["pairId"]
          properties:
            pairId:
              description: "Id of the pairing device"
              type:"string"
              required: true
            type:
              description: "Device typ"
              type: "string"
              enum: ["HeatingThermostat","ShutterContact"]
              required: true
      refTemp:
        description: "The reference temperature expression"
        type: "string"
        required: true
      comfyTemp:
        description: "The defined comfort mode temperature"
        type: "number"
        default: 21
      ecoTemp:
        description: "The defined eco mode temperature"
        type: "number"
        default: 17
      guiShowModeControl:
        description: "Show the mode buttons in the gui"
        type: "boolean"
        default: true
      guiShowPresetControl:
        description: "Show the preset temperatures in the gui"
        type: "boolean"
        default: true
      guiShowTemperatureInput:
        description: "Show the temperature input spinbox in the gui"
        type: "boolean"
        default: true
      guiShowMeasuredTemperature:
        description: "Show the measured temperature in the gui"
        type: "boolean"
        default: true
      guiShowBatteryState:
        description: "Show the battery state in the gui"
        type: "boolean"
        default: true
      guiShowConfigButton:
        description: "Show a button which which when pressed, transfers the config (eco Mode Settings etc.) to the device."
        type: "boolean"
        default: false
      minimumTemperature:
        description: "The defined minimum temperature that can be set ON THE DEVICE ITSELF"
        type: "number"
        default: 4.5
      maximumTemperature:
        description: "The defined maximum temperature that can be set ON THE DEVICE ITSELF"
        type: "number"
        default: 30.5
      measurementOffset:
        description: "The defined measurement offset"
        type: "number"
        default: 0
      windowOpenTemperature:
        description: "The defined window open temperature mode temperature"
        type: "number"
        default: 4.5
    }
  }
}
