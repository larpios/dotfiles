#!/usr/bin/env nu

const BACKUP_DIR = $nu.home-dir | path join '.backup'
const SCRIPT_PATH = (path self)
const SCRIPT_DIR = $SCRIPT_PATH | path dirname
type Repo = record<url: string, dest: path>

def main [
    --force (-f)      # Overwrite existing files/symlinks
    --dry-run (-n)    # Show what would be done without making changes
] {
    if $dry_run {
        print "(Dry-run mode active: no changes will be made)"
    }

    print "--- Processing core dots ---"
    symlink-in-dir 'dots' '' --exclude ['.config'] --force=$force --dry-run=$dry_run
    symlink-in-dir 'dots' '.config' --force=$force --dry-run=$dry_run

    match $nu.os-info.name {
        'macos' => {
            print "--- Processing macOS specifics ---"
            let macos_links = [
                {
                    src: '~/.config/nushell'
                    dest: '~/Library/Application Support/nushell'
                }
            ]
            handle-symlinks $macos_links --force=$force --dry-run=$dry_run
        }
        'windows' => {
            print "--- Processing Windows specifics ---"
            symlink-in-dir 'windows/dots' '' --exclude ['Documents'] --force=$force --dry-run=$dry_run
            symlink-in-dir 'windows/dots' 'Documents' --force=$force --dry-run=$dry_run
        }
        _ => {
            print $"No specific setup for OS: ($nu.os-info.name)"
        }
    }

    print "--- Cloning external repositories ---"
    let externals: list<Repo> = [
        {url: (github nvim-config), dest: '~/.config/nvim'}
    ]
    clone-repos $externals --force=$force --dry-run=$dry_run

    print "--- Setup complete ---"
}

# Symlink all files inside a directory to the home directory
def symlink-in-dir [
    base_dir: path       # Source Path. Enumerate through everything inside this directory.
    relative_path: path  # Relavive path from the source directory and the home directory.
    --exclude (-e): list<string> = []
    --force (-f)
    --dry-run (-n)
] {
    let source_root = $SCRIPT_DIR | path join $base_dir
    let search_dir = $source_root | path join $relative_path

    if not ($search_dir | path exists) {
        print $"Skipping: ($search_dir) does not exist."
        return
    }

    glob ($search_dir | path join '*')
    | each { |entry|
        let file_name = $entry | path basename
        if ($file_name in $exclude) or ($file_name == '.' or $file_name == '..') { return }

        let rel_path = $entry | path relative-to $source_root
        let dest = $nu.home-dir | path join $rel_path
        
        handle-symlinks [{ src: $entry, dest: $dest }] --force=$force --dry-run=$dry_run
    }
}

# Create symlinks with backup and force support
def handle-symlinks [links: list<record<src: any, dest: any>>, --force(-f), --dry-run(-n)] {
    for link in $links {
        let src = $link.src | path expand -n
        let dest = $link.dest | path expand -n

        if ($dest | path expand) == ($src | path expand) {
            # Already correct, skip
            continue
        }

        # `path exists` returns false against broken symlinks
        if ($dest | path exists) or (is-broken-link $dest) {
            if $force {
                print $"Overwriting ($dest)..."
                if not $dry_run {
                    rm -rf $dest
                }
            } else {
                print $"($dest) already exists, backing up..."
                backup-file $dest --dry-run=$dry_run

                # If backup failed to move the file (and it's not a dry run), 
                # we should skip to avoid nesting symlinks.
                if not $dry_run and ($dest | path exists) {
                    print $"Warning: ($dest) still exists after backup, skipping to avoid nested symlinks."
                    continue
                }
            }
        }

        print $"Symlinking ($src) -> ($dest)"
        if not $dry_run {
            mkdir ($dest | path dirname)
            if $nu.os-info.name == 'windows' {
                if ($src | path type) == 'dir' {
                    ^mklink /D $dest $src
                } else {
                    ^mklink $dest $src
                }
            } else {
                rm -rf $dest
                ^ln -sfn $src $dest
            }
        }
    }
}

# Helper to check for broken symlinks (which 'path exists' returns `false` against)
def is-broken-link [p: path] {
    # Make sure it's a symlink to begin with
    if ($p | path type) != 'symlink' {
        return false
    }

    try {
        $p | path expand --strict
    } catch {
        return true
    }

    return false
}

# Backup a file or directory
def backup-file [target: path, --dry-run(-n)] {
    if not ($target | path exists) { return }

    let name = $target | path basename
    let timestamp = date now | format date "%Y%m%d_%H%M%S"
    let backup_path = $BACKUP_DIR | path join $"($name)_($timestamp)"

    print $"Backing up ($target) to ($backup_path)"
    if not $dry_run {
        mkdir $BACKUP_DIR
        mv $target $backup_path
    }
}

# Clone repositories using jj (preferred) or git
def clone-repos [repos: list<Repo>, --force(-f), --dry-run(-n)] {
    let has_jj = which jj | is-not-empty
    let has_git = which git | is-not-empty

    if not $has_jj and not $has_git {
        print -e "Neither 'jj' nor 'git' found in PATH."
        return
    }

    for repo in $repos {
        let dest = $repo.dest | path expand -n

        if ($dest | path exists) {
            if $force {
                print $"Removing existing directory ($dest) for re-clone..."
                if not $dry_run { rm -rf $dest }
            } else {
                print $"($dest) already exists, skipping clone."
                continue
            }
        }

        if $dry_run {
            let tool = if $has_jj { "jj" } else { "git" }
            print $"[dry-run] ($tool) clone ($repo.url) ($dest)"
            continue
        }

        if $has_jj {
            print $"Cloning ($repo.url) using jj..."
            jj git clone $repo.url $dest
        } else {
            print $"Cloning ($repo.url) using git..."
            git clone $repo.url $dest
        }
    }
}

# Return full github repo URL
def github [
    repo: string # Repo name
    --owner (-o): string = "larpios" # Owner of the repo
] {
    $"https://github.com/($owner)/($repo)"
}
