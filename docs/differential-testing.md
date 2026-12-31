# Comparing state tests with revme

Use Zig 0.15.2, Python 3.10 or later and Rust with Cargo. From the repository root, build the installed CLI and install the pinned reference runner.

```sh
zig build -Doptimize=ReleaseSafe
cargo install --locked --git https://github.com/bluealloy/revm --tag v120 revme
scripts/diff_revm.py fixtures/state_tests
```

Supply a directory containing official JSON state tests. The repository only includes a sample in zig-evm's own format. To reproduce the Cancun run with [ethereum/tests](https://github.com/ethereum/tests), extract the Cancun subset into a temporary directory.

```sh
work=$(mktemp -d)
curl -fsSL https://raw.githubusercontent.com/ethereum/tests/develop/fixtures_general_state_tests.tgz -o "$work/tests.tgz"
echo "82bc3cb1c23f48b2b8a2b3d9cb5d9b96ddf6c31683f75368173bee3b25a24274  $work/tests.tgz" | sha256sum -c -
tar -xzf "$work/tests.tgz" -C "$work" GeneralStateTests/Cancun
python3 scripts/diff_revm.py --zigevm zig-out/bin/state-test --revme "$(which revme)" "$work/GeneralStateTests/Cancun"
```

The script searches recursively and pairs outcomes within each file by test name, case-insensitive fork and transaction indexes (data/gas/value). It groups differences by fork and fixture category directory. The directory identifies the suite under investigation. A difference can also come from transaction processing or the test harness.

The summary separates paired disagreements from missing outcomes. For example, revme v120 skips some expected exceptions before execution. A completed report exits 0 even with disagreements. A runner failure, malformed output or empty directory exits 2. Files with runner errors are excluded from the counts.

## Inspecting one case

```sh
file="$work/GeneralStateTests/Cancun/stEIP5656-MCOPY/MCOPY.json"
zig-out/bin/state-test --json-outcome "$file"
revme statetest --json-outcome "$file"
```

Zig writes one JSON object per post case to stdout and exits 1 if any case fails. Each object contains `name`, `fork`, `pass`, `stateRoot`, `gasUsed`, `logsHash`, `error`, `d`, `g` and `v`. The script accepts revme's `test` and `logsRoot`/`postLogsHash` aliases on either output stream. It compares pass status, state root, gas used and log hash. Diagnostic wording is ignored.

Each case starts from its own pre-state. The CLI computes the trie root and log hash from the resulting accounts and logs. It checks the fixture commitments or the presence of an expected transaction exception. The current EVM uses one ruleset for all fork labels, requires an explicit sender, and lacks full fee settlement and blob transaction handling. Access lists (`accessLists[d]`) are passed to the transaction. These limitations can affect multiple categories. The local `pre/txs/post` format still supports partial account checks and yields one aggregate JSON outcome per file.

Run the offline regression tests with `zig build recording-test` and `python3 -m unittest discover -s scripts`.
