use std repeat

export def repeat [
    count: int # How many times to repeat
] : string -> string {
    $in | repeat $count | str join
}

# Escape a raw string for safe embedding in a double-quoted Nushell string literal.
# Escapes: \  "  $  (  `  and converts CR/LF to \r / \n.
# Example: 'total: $5 (USD)' | escape-double  =>  total: \$5 \(USD)
export def escape-double []: string -> string {
    let input = $in

    let escaped = $input
    | str replace -a '\' '\\'
    | str replace -a '"' '\"'
    | str replace -a '(' '\('
    | str replace -a '$' '\$'
    | str replace -a '`' '\`'
    | str replace -a "\r" '\r'
    | str replace -a "\n" '\n'

    $escaped
}

# Reverse of escape-double: convert escape sequences back to literal characters.
# Single left-to-right pass, so e.g. '\\n' (escaped backslash + 'n') correctly
# becomes '\n' (backslash + 'n'), not a newline.
# Example: 'total: \$5 \(USD)' | unescape-double  =>  total: $5 (USD)
export def unescape-double []: string -> string {
    mut result = ""
    mut escaped = false

    for char in ($in | split chars) {
        if $escaped {
            $result += (match $char {
                'n' => "\n",
                'r' => "\r",
                '\' | '"' | '$' | '(' | '`' => $char,
                _ => $"\\($char)"
            })
            $escaped = false
        } else if $char == '\' {
            $escaped = true
        } else {
            $result += $char
        }
    }

    # Trailing lone backslash: preserve it
    if $escaped { $result += '\' }
    $result
}
