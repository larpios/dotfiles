const PLIST_DIR = "/Library/LaunchDaemons"
const BIN_PATH = "/usr/local/bin/kanata"
const CFG_PATH = "/etc/kanata/kanata.kbd"
const PLIST_LABEL = "dev.kanata.kanata"
const PLIST_PATH = $"($PLIST_DIR)/($PLIST_LABEL).plist"
const KARABINER_PLIST_URL = "https://raw.githubusercontent.com/jtroo/kanata/e7be2c2cea77ebe0a8c0362d961985228cd3a935/cfg_samples/karabiner-vhid-daemon.plist"
const KARABINER_LABEL = "org.pqrs.Karabiner-VirtualHIDDevice-Daemon"
const KARABINER_PLIST_PATH = $"($PLIST_DIR)/($KARABINER_LABEL).plist"
const SCRIPT_PATH = path self

def setup-plist [label: string, path: string] {
    ^sudo chown root:wheel $path
    ^sudo chmod 644 $path
    # It exists with an error code if the plist is already registered
    ^sudo launchctl bootstrap system $path | ignore
    ^sudo launchctl enable $"system/($label)"
}

def remove-plist [label: string, path: string] {
    ^sudo launchctl bootout $"system/($label)"
    ^sudo rm -f $path
}

def "main" [] {

    # `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! `path self` IS A PARSE TIME COMMAND! 
    ^$nu.current-exe $SCRIPT_PATH --help
}

def "main install" [] {

    # Don't update the binary when it already exists, otherwise you have to remove and re-add the permissions every time.
    # It's so annoying and apparently there's not even a way to programmatically do that.
    # Why can't I just use my goddamn computer the way I want, Apple?
    #
    # My clanker said you can avoid having to re-add permissions every time by wrapping it into a .app bundle and
    # signing it?
    # Look it up later if this bothers you so much
    if not (^file $BIN_PATH) =~ 'executable' {
        print $"`kanata` executable for root not found. Installing..."
        # I have a `kanata.nu` file generated from `generate completions kanata`, and so when I run `which kanata`, the
        # first path is from my autoload nushell script... So just explicitly use the one installed with cargo.
        # Pretty dumb, ngl
        if not (which -a kanata | get path | any {|p| p ~= ($nu.home-dir | path join '.cargo')}) {
            print "kanata is not installed. installing kanata..."
            cargo install --git https://github.com/jtroo/kanata --features cmd
        }
        # Move it or copy it? IDK, I probably don't need to run it myself so move it ¯\_(ツ)_/¯
        ^sudo mv ($nu.home-dir | path join '.cargo/bin/kanata') $BIN_PATH
    }
    # Using `sudo` forces the use of the mkdir binary instead of the nushell built-in command?
    # So without the `-p` flag, it causes an error...
    ^sudo mkdir -p ($CFG_PATH | path dirname)
    ^sudo cp kanata.kbd $CFG_PATH

    ^sudo cp kanata.plist $PLIST_PATH
    setup-plist $PLIST_LABEL $PLIST_PATH

    http get $KARABINER_PLIST_URL | ^sudo tee $KARABINER_PLIST_PATH | ignore
    setup-plist $KARABINER_LABEL $KARABINER_PLIST_PATH
}

# Copy the .kbd file and restart the daemon. Use it when you have updated the config
def "main update" [] {
    ^sudo cp kanata.kbd $CFG_PATH
    ^sudo launchctl kickstart -k $"system/($PLIST_LABEL)"
}

def "main uninstall" [] {
    ^sudo rm -f $BIN_PATH
    ^sudo rm -rf ($CFG_PATH | path dirname)
    remove-plist $PLIST_LABEL $PLIST_PATH
    remove-plist $KARABINER_LABEL $KARABINER_PLIST_PATH
}
