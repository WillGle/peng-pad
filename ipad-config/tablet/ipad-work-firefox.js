// Prefer one normal content process and discard background tabs on pressure.
// Firefox still uses separate processes where site isolation requires them.
pref("dom.ipc.processCount", 1);
pref("dom.ipc.processPrelaunch.enabled", false);
pref("browser.tabs.unloadOnLowMemory", true);
pref("browser.sessionstore.restore_on_demand", true);
pref("browser.cache.memory.capacity", 16384);
pref("network.prefetch-next", false);
pref("network.dns.disablePrefetch", true);
pref("browser.startup.page", 0);
pref("browser.newtabpage.enabled", false);
