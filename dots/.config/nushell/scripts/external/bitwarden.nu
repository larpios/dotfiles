export def --env "bw unlock-export" [
    --show-session-key (-s) # Show session key
] {
    if (bw unlocked) {
        print "It's already unlocked"
        return
    }

    let output = bw unlock | lines
    let session_key = $output | parse "$ export BW_SESSION=\"{session_key}\"" | get session_key | last

    if ($session_key | is-empty) {
        error make "Failed to unlock vault"
    }

    export-env {
        $env.BW_SESSION = $session_key
    }
    print "Successfully unlocked vault."
    if $show_session_key {
        print $"BW_SESSION: ($session_key)"
    }
}

export def --env "bw login-export" [
    --show-session-key (-s) # Show session key
] {
    if (bw logged-in) {
        print "You are already logged in."
        return
    }

    let output = bw login | lines
    let session_key = $output | parse "$ export BW_SESSION=\"{session_key}\"" | get session_key | last

    if ($session_key | is-empty) {
        error make "Failed to unlock vault"
    }

    export-env {
        $env.BW_SESSION = $session_key
    }
    print "Successfully unlocked vault."
    if $show_session_key {
        print $"BW_SESSION: ($session_key)"
    }
}

export def "bw logged-in" [] : nothing -> bool {
    not (bw status | from json | get status) =~ 'unauthenticated'
}

export def "bw unlocked" [] : nothing -> bool {
    (bw status | from json | get status) =~ unlocked
}
