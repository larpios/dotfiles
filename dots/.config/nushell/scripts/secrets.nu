use external/bitwarden.nu *
use misc.nu [is-exe export-compat]
use bitwarden ["bw unlock-export" "bw login-export" "bw unlocked" "bw logged-in"]
use std/log

export const SECRETS_FILE_PATH = $nu.home-dir | path join '.secrets.enc'
const AGE_PATH = $nu.home-dir | path join '.config/sops/age'
const AGE_KEY_PATH = $AGE_PATH | path join 'keys.txt'
const AGE_KEY_ID = '234609ae-ed35-4975-aacd-b42300b8ea64'
type Secret = record<name: string, id: string, path: list<any>>

const SECRETS: list<Secret> = [
    {
        name: GEMINI_API_KEY
        id: '6cc7a61b-ee54-43cb-937d-b3de00366597'
        path: ['notes']
    }
    {
        name: OPENROUTER_API_KEY
        id: 'f9dd10e5-3bf8-4fb2-aa71-b3e80114f7f4'
        path: ['fields' 0 'value']
    }
]

export def --env "secrets setup" [] {
    if not (is-exe bw) {
        error make "bitwarden is not installed"
    }

    let confirm = (
        input "Don't proceed unless you're on a private machine. Are you sure you want to setup age keys? (y/N) "
        | str lowercase
    ) == 'y'

    if not $confirm {
        print "Aborting"
        return
    }

    if ($AGE_KEY_PATH | path exists) {
        log warning "age key already exists"
    }
    if not (bw logged-in) {
        log warning "You are not currently logged in. Logging in..."
        bw login-export
    } else if not (bw unlocked) {
        log warning "Vault is not unlocked. Unlocking..."
        bw unlock-export
    }

    mkdir $AGE_PATH
    bw get notes $AGE_KEY_ID | save -f $AGE_KEY_PATH

    print $"Age key saved to: ($AGE_KEY_PATH)"

    let tmp = mktemp

    $SECRETS | each { |e|
        let item = bw get item $e.id | from json
        let value = $e.path | reduce -f $item { |it, acc| $acc | get $it }

        $"($e.name) = ($value)"
    } | str join "\n" | save -f $tmp

    secrets encrypt $tmp | save -f $SECRETS_FILE_PATH
    rm -fp $tmp

    print $'Secrets file created in ($SECRETS_FILE_PATH)'
}

export def --env "secrets export" [file: path = $SECRETS_FILE_PATH, --quiet] {
    if not ($file | path exists) {
        if not $quiet {
            error make $"Secrets file ($file) does NOT exist"
        }
        return
    }

    if not ($AGE_KEY_PATH | path exists) {
        if not $quiet {
            error make $"Age key does NOT exist"
        }
        return
    }

    secrets decrypt $file | lines | export-compat
}

# Encrypt a file
export def "secrets encrypt" [
    file: path, # The file to encrypt
    --save (-s) # Save the encrypted file
    --dest (-d): path # The path to save the encrypted file
] : [nothing -> string, nothing -> nothing] {
    if not (is-exe sops) {
        error make "sops is not installed"
    }

    let keys = parse-age

    if $save and $dest == null {
        log warning $"Saving encrypted file to: ($dest)"
    }
    let default_dest = $file | path parse | upsert extension {|f| 'enc' + if ($f.extension | is-not-empty) { '.' + $f.extension } else { '' } } | path join
    let $dest = $dest | default $default_dest

    let encrypted = ^sops encrypt --age $keys.public $file

    if $save {
        $encrypted | save -f $dest
    } else {
        $encrypted
    }
}

export def "secrets decrypt" [
    file: path, # The file to decrypt
    --save (-s) # Save the decrypted file
    --dest (-d): path # The path to save the decrypted file
] : [nothing -> string, nothing -> nothing] {
    if not (is-exe sops) {
        error make "sops is not installed"
    }

    let keys = parse-age

    let decrypted = ^sops decrypt $file

    if $save and $dest == null {
        log warning $"Saving decrypted file to: ($dest)"
    }
    let default_dest = $file | path parse | update extension {|f| $f.extension | str replace '.enc' '' }
    let $dest = $dest | default $default_dest

    if $save {
        $decrypted | save -f $dest
    } else {
        $decrypted
    }
}

# Extract email confidentials
export def "secrets extract-emails" [] {
    let bw_items = [
        '73c53e13-cb08-40a4-a846-ae41003e9705'
        '83c6fab2-5fd9-420c-a030-b0ce010cdfa9'
    ]

    let secrets = if ('~/.secrets' | path exists) {
        secrets decrypt ~/.secrets | from json
    } else {
        {}
    }

    let keys = parse-age

    let email = $bw_items | each { |it|
        bw get item $it 
        | from json 
        | select name login.username login.password fields 
        | rename name username password fields 
        | update fields { |it| 
            $it.fields 
            | each { |f|
                $f | select name value | transpose -rd 
            }
            | into record
        }
    }
    let email = $email | reject fields | merge $email.fields
    let new_secrets = $secrets | upsert email $email

    $new_secrets | to json | ^sops encrypt --age $keys.public /dev/stdin | save -f ~/.secrets
}

def parse-age []: nothing -> record<public: string, private: string> {
    if not ($AGE_KEY_PATH | path exists) {
        error make "age key does not exist. First run 'secret setup'"
    }

    let public_key = open $AGE_KEY_PATH | lines | parse "# public key: {public_key}" | get public_key | last
    let private_key = open $AGE_KEY_PATH | lines | last

    {public: $public_key, private: $private_key}
}
