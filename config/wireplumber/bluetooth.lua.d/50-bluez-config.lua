bluez_monitor.properties = {
  ["bluez5.enable-sbc-xq"] = true,
  ["bluez5.enable-msbc"] = true,
  ["bluez5.enable-hw-volume"] = true,
  ["bluez5.roles"] = "[ a2dp_sink a2dp_source hfp_hf hsp_hs ]",
  ["bluez5.codecs"] = "[ sbc sbc_xq ldac aptx aptx_hd aac ]",
}

bluez_monitor.rules = {
  {
    matches = {
      {
        { "device.name", "matches", "bluez_card.*" },
      },
    },
    apply_properties = {
      ["bluez5.auto-connect"] = "[ a2dp_sink hfp_hf ]",
      ["bluez5.autoswitch-profile"] = true,
      ["bluez5.hw-volume"] = "[ a2dp_sink ]",
      ["bluez5.a2dp.ldac.quality"] = "hq",
      ["device.profile"] = "a2dp-sink",
    },
  },
  {
    matches = {
      {
        { "node.name", "matches", "bluez_output.*" },
      },
    },
    apply_properties = {
      ["priority.session"] = 2500,
      ["priority.driver"] = 2500,
      ["node.pause-on-idle"] = false,
      ["session.suspend-timeout-seconds"] = 0,
    },
  },
  {
    matches = {
      {
        { "node.name", "matches", "bluez_input.*" },
      },
    },
    apply_properties = {
      ["node.pause-on-idle"] = false,
      ["session.suspend-timeout-seconds"] = 0,
    },
  },
}
