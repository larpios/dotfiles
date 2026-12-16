# Stupid herdr's plugin manager hardcodes the absolute path to the plugin dir, breaking the flow across different OSes,
# which is pretty dumb. WTH is the point of the plugin manager at this point?

def "main" [] {
    herdr plugin link ~/.local/share/nvim/lazy/smart-splits-backend-herdr
}
