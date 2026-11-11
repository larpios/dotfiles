export def --env "bw unlock-export" [
    --show-session-key (-s) # Show session key
] {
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
