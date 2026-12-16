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

if (is-exe gh) {
    # Fetch GITHUB_TOKEN in a background job so startup never blocks on `gh`.
    # The job sends the token to the main thread (id 0); the pre_prompt hook
    # below picks it up non-blockingly and sets $env.GITHUB_TOKEN.
    job spawn -d 'Fetch GitHub token' {|| 
        let res = gh auth token | complete
        if $res.exit_code == 0 {
            ($res.stdout | str trim) | job send 0
        }
    } | ignore

    $env.config.hooks.pre_prompt = (
        $env.config.hooks.pre_prompt?
        | default []
        | append {||
            if ($env.GITHUB_TOKEN? | is-empty) {
                try {
                    $env.GITHUB_TOKEN = (job recv --timeout 0sec | str trim)
                } catch { }
            }
        }
    )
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
