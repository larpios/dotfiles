export def backup [
    ...files: path,
    --suffix (-s): string = 'bak'
    --timestamp (-t) # Append a timestamp instead of overwriting
] {
    if ($suffix | is-empty) {
        error make {
            msg: $"`suffix` CANNOT be empty"
            labels: [
                {
                    text: 'The suffix is empty'
                    span: (metadata $suffix).span
                }
            ]
        }
    }

    mut overwrite_all = false

    for file in $files {
        if not ($file | path exists) {
            error make {
                msg: $"The file `($file)` does NOT exist"
                labels: [
                    {
                        text: 'Does NOT exist'
                        span: (metadata $file).span
                    }
                ]
            }
        }

        mut backup = $"($file).($suffix)"

        # Add timestamp dynamically to the backup name
        if $timestamp {
            let ts = date now | format date "%Y%m%d_%H%M%S"
            $backup = $"($file).($ts).($suffix)"
        }

        if ($backup | path exists) and not $overwrite_all {
            let options_str = if ($files | length) > 1 { "(y)es/(N)o/(a)ll/(q)uit" } else { "(y)es/(N)o" }
            let confirm = (
                input $"Do you want to overwrite `($backup)`? [($options_str)]: "
                | str lowercase
            )

            match $confirm {
                "q" | "quit" => {
                    print 'Aborting backup...'
                    return
                }
                "a" | "all" => { $overwrite_all = true }
                "y" | "yes" => { }
                _ => {
                    print $"Skipping `($file)`..."
                    continue
                }
            }
        }

        cp -r $file $backup
    }
}

export def swap [
    file_a: path,
    file_b: path
    --symlink (-s) # Resolve when either of them is a symlink to the other file.
] {
    let real_a = $file_a | path expand
    let real_b = $file_b | path expand

    if $real_a == $real_b {
        if $symlink {
            let is_both_sym = [$file_a $file_b] | all {|f| $f | is-symlink }

            if not $is_both_sym {
                if ($file_a | is-symlink) {
                    rm $file_a
                    mv $file_b $file_a
                    #
                    # TODO: symlink recreate logic needed here.
                    # The original `symlink create` had no arguments and was broken.
                    # This branch requires implementation based on intended behavior.
                    #
                } else { }

                return
            }
        } else {
            error make {
                msg: $"Cannot swap a file with itself: `($file_a)`"
                labels: [
                    {
                        text: 'Same file specified'
                        span: (metadata $file_a).span
                    }
                ]
            }
        }
    }

    let dir = $file_a | path dirname
    let tmp = $dir | path join $".swap_tmp_(random chars --length 8)"

    mv $file_a $tmp
    mv $file_b $file_a
    mv $tmp $file_b
}

# Compute relative path from link_dir to target
export def relative-path [target: path, link_dir: path] {
    let t_parts = $target | path expand | path split
    let d_parts = $link_dir | path expand | path split

    # Different drive letters on Windows cannot be relative
    if $t_parts.0 != $d_parts.0 {
        return ($target | path expand)
    }

    mut common = 0
    let max_len = [$t_parts $d_parts] | each { length } | math min
    while $common < $max_len and ($t_parts | get $common) == ($d_parts | get $common) {
        $common += 1
    }

    let ups = 0..<((($d_parts | length) - $common)) | each { ".." }
    let downs = $t_parts | skip $common
    let rel = $ups | append $downs

    if ($rel | is-empty) {
        "."
    } else {
        $rel | path join
    }
}

# Check whether a given path is a symbolic link.
#
# Returns `true` if the path is a symlink and its target exists.
# Returns `false` for regular files, or directories.
export def is-symlink []: string -> bool, list<string> -> list<bool> {
    let input = $in

    if ((($input | describe).type) | str starts-with 'list<') {
        $input | each { symlink is-valid }
    } else {
        if not ($input | path exists --no-symlink) {
            error make {
                msg: $"($input) does not exist"
                labels: [
                    {
                        text: 'Path does not exist'
                        span: (metadata $input).span
                    }
                ]
            }
        }

        ($input | path type) == 'symlink'
    }
}

module symlink {
    export def is-valid []: string -> bool, list<string> -> list<bool> {
        let input = $in

        if ((($input | describe).type) | str starts-with 'list<') {
            return ($input | each { symlink is-valid })
        }

        if not ($input | is-symlink) {
            false
        } else {
            $input | path exists
        }
    }

    export def is-broken []: string -> bool, list<string> -> list<bool> {
        $in | symlink is-valid | each {|v| not $v }
    }

    export def "follow" []: string -> string, list<string> -> list<string> {
        let path_input = $in

        if ((($path_input | describe).type) | str starts-with 'list<') {
            return ($path_input | each { symlink follow })
        }

        if ($path_input | is-empty) {
            return ''
        }

        if not ($path_input | path exists) {
            error make {
                msg: $"($path_input) does not exist"
                labels: [
                    {
                        text: 'Path does not exist'
                        span: (metadata $path_input).span
                    }
                ]
            }
        }
        if not ($path_input | is-symlink) {
            error make {
                msg: $"($path_input) is not a symlink"
                labels: [
                    {
                        text: 'Path is not a symlink'
                        span: (metadata $path_input).span
                    }
                ]
            }
        }

        $in | path expand
    }

    # Convert a symlink to its target file
    export def into-target [
        link: path
        --copy-to (-c): oneof<path, nothing> = null # Instead of replacing the symlink, copy to the given path
        --yes (-y) # Don't prompt for confirmation
    ] {
        let link_target = $link | symlink follow
        let dest = $copy_to | default $link

        if not $yes and ($dest | path exists) {
            let overwrite = input $"Do you want to overwrite `($dest)` with `($link_target)`? [y/N]: " | str lowercase

            if $overwrite == 'y' {
                rm $dest
                cp $link_target $dest
            }
        } else {
            cp -i $link_target $dest
        }
    }

    # Create a symbolic link.
    # Supports Windows style symlinks using `mklink` when available.
    export def create [
        ...paths: path,               # TARGET... LINK_NAME or TARGET... DIRECTORY
        --symbolic (-s),              # Make symbolic links instead of hard links
        --force (-f),                 # Remove existing destination files
        --no-dereference (-n),        # Treat LINK_NAME as a normal file if it is a symlink to a directory
        --relative (-r),              # With -s, create links relative to link location
        --verbose (-v),               # Print name of each linked file
        --target-directory (-t): path,# Specify the DIRECTORY in which to create the links
        --no-target-directory (-T),   # Treat LINK_NAME as a normal file always
        --junction (-j),              # [Windows extension] Create a directory junction (no admin/dev mode needed)
    ] {

        # On Unix systems, delegate directly to the native ln binary
        if $nu.os-info.name != "windows" {
            mut args = []
            if $symbolic { $args = ($args | append "-s") }
            if $force { $args = ($args | append "-f") }
            if $no_dereference { $args = ($args | append "-n") }
            if $relative { $args = ($args | append "-r") }
            if $verbose { $args = ($args | append "-v") }
            if $no_target_directory { $args = ($args | append "-T") }
            if $target_directory != null { $args = ($args | append ["-t" $target_directory]) }

            ^ln ...$args ...$paths
            return
        }

        # --- Windows Implementation ---
        if ($paths | is-empty) {
            error make {msg: "ln: missing file operand"}
        }

        # Helper to create a single link on Windows
        def win-link-single [target: path, link_name: path] {
            # Check if destination already exists
            let dest_exists = ($link_name | path exists) or (($link_name | path type) == "symlink")
            if $dest_exists {
                if $force {
                    rm -rf $link_name
                } else {
                    error make {
                        msg: $"ln: failed to create link '($link_name)': File exists"
                    }
                }
            }

            let target_type = $target | path type
            let final_target = if $relative and ($symbolic or $junction) {
                relative-path $target ($link_name | path dirname)
            } else {
                $target
            }

            if $junction {
                if $target_type != "dir" {
                    error make {
                        msg: $"ln: junctions can only target directories: '($target)'"
                    }
                }
                mklink /J $link_name $final_target | ignore
            } else if $symbolic {
                if $target_type == "dir" {
                    mklink /D $link_name $final_target | ignore
                } else {
                    mklink $link_name $final_target | ignore
                }
            } else {
                # Default: hard link
                if $target_type == "dir" {
                    error make {
                        msg: $"ln: '($target)': hard link not allowed for directory"
                    }
                }
                if not ($target | path exists) {
                    error make {
                        msg: $"ln: failed to access '($target)': No such file or directory"
                    }
                }
                mklink /H $link_name $target | ignore
            }

            if $verbose {
                print $"'($link_name)' -> '($final_target)'"
            }
        }

        # Resolve target(s) and destination(s) using GNU ln operand rules
        if $target_directory != null {
            if $no_target_directory {
                error make {
                    msg: "ln: cannot combine --target-directory (-t) and --no-target-directory (-T)"
                }
            }
            for target in $paths {
                let link_name = $target_directory | path join ($target | path basename)
                win-link-single $target $link_name
            }
        } else if ($paths | length) == 1 {
            # Single argument: ln -s /path/to/file -> creates ./file
            let target = $paths.0
            let link_name = $target | path basename
            win-link-single $target $link_name
        } else if ($paths | length) == 2 {
            let target = $paths.0
            let dest = $paths.1
            let dest_type = $dest | path type
            let is_dest_dir = if $no_dereference {
                $dest_type == "dir"
            } else {
                ($dest | path expand | path type) == "dir"
            }

            if $is_dest_dir and (not $no_target_directory) {
                let link_name = $dest | path join ($target | path basename)
                win-link-single $target $link_name
            } else {
                win-link-single $target $dest
            }
        } else {
            # 3+ arguments: last argument must be a directory
            if $no_target_directory {
                error make {msg: "ln: extra operand with -T"}
            }
            let dest_dir = $paths | last
            let targets = $paths | drop 1
            if ($dest_dir | path expand | path type) != "dir" {
                error make {msg: $"ln: target '($dest_dir)' is not a directory"}
            }
            for target in $targets {
                let link_name = $dest_dir | path join ($target | path basename)
                win-link-single $target $link_name
            }
        }
    }
}
export use symlink
