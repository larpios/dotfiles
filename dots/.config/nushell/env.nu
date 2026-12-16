use misc.nu is-exe
use std/util 'path add'
const AUTOLOAD_DIR = $nu.config-path | path dirname | path join "autoload"

if not ($AUTOLOAD_DIR | path exists) {
    mkdir $AUTOLOAD_DIR
}

const ENV_DIRS = [
    '/nix/var/nix/profiles/default/bin'
    '~/.nix-profile/bin'
    '/usr/bin'
    '/usr/local/bin'
    '/bin'
    '/opt/homebrew/bin'
    '~/.cargo/bin'
    '~/.local/bin'
    '~/.cache/.bun/bin'
    '~/.bun/bin'
]

for $dir in $ENV_DIRS {
    path add $dir
}

if (is-exe direnv) {
    $env.config.hooks.pre_prompt = (
        $env.config.hooks.pre_prompt?
        | default []
        | append {||
            ^direnv export json
            | from json --strict
            | default {}
            | items {|key, value|
                let value = do (
                    {
                        "PATH": {
                            from_string: {|s| $s | split row (char esep) | path expand --no-symlink }
                                         to_string: {|v| $v | path expand --no-symlink | str join (char esep) }
                        }
                    }
                    | merge ($env.ENV_CONVERSIONS? | default {})
                    | get ([[value, optional, insensitive]; [$key, true, true] [from_string, true, false]] | into cell-path)
                    | if ($in | is-empty) { {|x| $x} } else { $in }
                ) $value
                return [ $key $value ]
            }
            | into record
            | load-env
        }
    )
}

if (is-exe gh) {
    load-env {
        GITHUB_TOKEN: (gh auth token)
    }
}

# Generates and caches shell integration scripts (starship, mise, zoxide, atuin, carapace)  
# into `autoload/` directory. Scripts are regenerated if they don't exist or are older  
# than 7 days. The generation runs in the background so it never blocks shell startup.
def gen-script [cmd: string, script: string] {
    def is-stale [file: string]: nothing -> bool {
        let file_path = $AUTOLOAD_DIR | path join $file
        if not ($file_path | path exists) {
            true
        } else {
            let modified = (ls $file_path).modified.0
            ((date now) - $modified) > 7day
        }
    }
    if (is-exe $cmd) and (is-stale $"($cmd).nu") {
        let output = (^$cmd $script | complete)
        if $output.exit_code == 0 {
            $output.stdout | save -f ($AUTOLOAD_DIR | path join $"($cmd).nu")
        }
    }
}

job spawn -d 'Generate autoload scripts' -k { || 
    gen-script 'starship' (^starship init nu)
    gen-script 'mise' (^mise activate nu)
    gen-script 'zoxide' (^zoxide init nushell)
    gen-script 'carapace' (^carapace _carapace nushell)
    gen-script 'atuin' (^atuin init nu)
} | ignore
