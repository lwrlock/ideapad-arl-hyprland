table.insert(alsa_monitor.rules, {
  matches = {
    {
      { "node.name", "matches", "alsa_output.usb-*" },
    },
  },
  apply_properties = {
    ["priority.session"] = 2200,
    ["priority.driver"] = 2200,
  },
})
