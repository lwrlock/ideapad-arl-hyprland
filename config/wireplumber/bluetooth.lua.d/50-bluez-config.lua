bluez_monitor.properties = {
  ["bluez5.enable-sbc-xq"] = true,
  ["bluez5.enable-msbc"] = false,
  ["bluez5.enable-hw-volume"] = true,
  ["bluez5.roles"] = "[ a2dp_sink ]",
  ["bluez5.codecs"] = "[ aac ldac aptx_hd aptx sbc_xq sbc ]",
}

bluez_monitor.rules = {
  {
    matches = {
      {
        { "device.name", "matches", "bluez_card.*" },
      },
    },
    apply_properties = {
      ["bluez5.auto-connect"]  = "[ a2dp_sink ]",
      ["bluez5.autoswitch-profile"] = false,
      ["bluez5.hw-volume"] = "[ a2dp_sink ]",
      ["bluez5.a2dp.ldac.quality"] = "hq",
      ["bluez5.a2dp.aac.bitratemode"] = 5,
      ["device.profile"] = "a2dp-sink",
    },
  },
  {
    matches = {
      {
        { "node.name", "matches", "bluez_input.*" },
      },
      {
        { "node.name", "matches", "bluez_output.*" },
      },
    },
    apply_properties = {
      ["node.latency"] = "2048/48000",
      ["node.pause-on-idle"] = false,
      ["session.suspend-timeout-seconds"] = 0,
    },
  },
}
