# The game's checks, headless: every tests/check_*.tscn and tests/drive_*.tscn whose name holds one of the given words, or all.
# Prints one row for each that failed and a count; exits 1 if any did. An error in a script does not change the engine's exit
# code, so the output is searched for it. Run in the project: nu tools/run_checks.nu [career settlers]
# In ai.nu's scratch copy (AI_CODE_REAL_DIR is set) the recordings of the original game, ../analysis, are linked beside the copy.

def check [name: string] {
    let r = (^timeout 110 godot --headless --fixed-fps 60 --path . $"res://tests/($name).tscn" | complete)
    let said = ($"($r.stdout)\n($r.stderr)" | ansi strip | lines)
    let errors = ($said | where {|l| $l =~ 'SCRIPT ERROR' } | length)
    let why = ($said | where {|l| $l =~ 'SCRIPT ERROR|WRONG|Parse Error' } | first 5 | str join ' | ')
    {check: $name, ok: ($r.exit_code == 0 and $errors == 0), exit: $r.exit_code, errors: $errors, why: $why}
}

def main [...words: string] {
    let real = ($env.AI_CODE_REAL_DIR? | default '')
    if $real != '' and not ('../analysis' | path exists) { ^ln -sfn ($real | path dirname | path join analysis) ../analysis }
    let all = (glob tests/{check,drive}_*.tscn | each {|f| $f | path parse | get stem } | sort)
    let names = ($all | where {|n| ($words | is-empty) or ($words | any {|w| $n | str contains $w }) })
    if ($names | is-empty) { error make --unspanned {msg: $"no check is called like ($words | str join ', ')"} }
    let results = ($names | par-each --threads 6 {|n| check $n })
    let failed = ($results | where not ok | sort-by check)
    $failed | each {|f| print $"($f.check): exit ($f.exit), ($f.errors) script errors: ($f.why)" }
    print $"($results | length) checks, ($failed | length) failed"
    if ($failed | is-not-empty) { exit 1 }
}
