TabletConfig = {}

-- Apps on the home screen. jobs = which jobs open it. resource = who answers its calls
-- (the tablet calls '<resource>:tablet:<action>'). An app without jobs is shown greyed out.
TabletConfig.Apps = {
    { id = 'toolmaster', label = 'Tool Master', resource = 'mars_toolmaster', jobs = { toolmaster = true },
      color = 'linear-gradient(135deg,#f59e0b,#ea580c)', icon = 'wrench' },
    { id = 'police', label = 'Police MDT', color = 'linear-gradient(135deg,#1d4ed8,#1e3a8a)', icon = 'list', note = 'Coming later' },
    { id = 'ems', label = 'EMS', color = 'linear-gradient(135deg,#ef4444,#b91c1c)', icon = 'box', note = 'Coming later' },
    { id = 'mechanic', label = 'Mechanic', color = 'linear-gradient(135deg,#10b981,#047857)', icon = 'gear', note = 'Coming later' },
    { id = 'realestate', label = 'Real Estate', color = 'linear-gradient(135deg,#8b5cf6,#6d28d9)', icon = 'bank', note = 'Coming later' },
    { id = 'news', label = 'Weazel News', color = 'linear-gradient(135deg,#64748b,#334155)', icon = 'tag', note = 'Coming later' },
}

TabletConfig.Item = 'mars_tablet'
TabletConfig.Prop = { model = 'prop_cs_tablet', bone = 28422, pos = vec3(0.0, 0.0, 0.03), rot = vec3(0.0, 0.0, 0.0) }
TabletConfig.Anim = { dict = 'amb@code_human_in_bus_passenger_idles@female@tablet@base', clip = 'base' }
