# Does Vivaldi's tab hibernation actually free memory?

Vivaldi [posted a tip](https://social.vivaldi.net/@Vivaldi/117008678700139761):

> Tip of the day! Save precious system memory by manually hibernating every background tab.
> Right-click on any tab > Hibernate > Hibernate Background Tabs. ✅

This repo is the script I used to check that claim, plus the raw data from the run.

**Short answer: yes.** Hibernating background tabs killed 16 processes holding 3,434 MB.

## How the test works

Vivaldi is Chromium-based, so each tab (roughly) gets its own renderer process.
Hibernation works by *killing that process* and keeping only the tab-strip entry and
enough navigation state to reload the page later. So the test is simply: count the
renderer processes and add up their memory, before and after.

`vivaldi-mem.sh` snapshots every Vivaldi process from `ps`, splits them into
**renderers** (tabs) and **other** (browser, GPU, network, utilities), and diffs
two snapshots — including which PIDs disappeared and which appeared.

```sh
./vivaldi-mem.sh before    # with tabs loaded
# right-click a tab > Hibernate > Hibernate Background Tabs, wait ~10s
./vivaldi-mem.sh after     # prints the comparison
```

## Results

Vivaldi 8.1.4087.61, macOS 15 (Darwin 25.5.0). Raw snapshots in [`results/`](results/).

### Baseline — 31 tabs loaded

| | processes | RSS |
|---|---|---|
| renderers (tabs) | 31 | 7,347.3 MB |
| other Vivaldi | 10 | 1,348.9 MB |
| **total** | **41** | **8,696.2 MB** |

### Immediately after hibernating ([run 1](results/after-run1.txt))

| | before | after | change |
|---|---|---|---|
| renderer processes | 31 | 17 | **−14** |
| renderer RSS | 7,347.3 MB | 3,798.5 MB | **−3,548.8 MB** |
| total Vivaldi RSS | 8,696.2 MB | 5,031.1 MB | **−3,665.1 MB** |

16 processes vanished from the process table, together holding **3,434 MB** — the
largest a single tab at 480 MB. These are real process exits, not processes that
merely shrank.

### The same test re-run later ([run 2](results/after-run2.txt))

Re-running `after` some minutes later against the same baseline shows a *smaller*
net saving — which is worth publishing, because it is the most misread part of this
kind of measurement:

| | before | after | change |
|---|---|---|---|
| renderer processes | 31 | 25 | −6 |
| renderer RSS | 7,347.3 MB | 5,694.0 MB | −1,653.3 MB |

Hibernation did not do less work the second time. **The identical 16 PIDs are gone in
both runs.** What changed is that 9 new renderer processes (1,789 MB) had appeared in
the meantime, as tabs were opened or clicked back to life:

```
freed by hibernation   −3,434 MB   (16 processes died — same list in both runs)
opened since           +1,789 MB   (9 new processes)
                       ──────────
net                    −1,645 MB   (script reports −1,653; remainder is drift)
```

So *gross* saving is a property of hibernation; *net* saving is a property of how you
use the browser afterwards.

## Caveats — read these before quoting the numbers

- **RSS double-counts shared memory.** Every Chromium process maps the same framework
  pages, and `ps` charges them to each process. So the MB totals are an **upper bound**
  on what was handed back to the OS. The trustworthy signals are the process count and
  the list of PIDs that disappeared — those are unambiguous.
- **Not every tab hibernates.** Vivaldi skips the active tab in each window, tabs
  playing audio, and tabs holding unsaved form input. 17 renderers survived here.
- **`other` is not a clean control.** In run 1 the non-renderer total also fell,
  1,348.9 → 1,232.6 MB, because one non-renderer process (pid 3796, 113 MB) exited
  too. That accounts for essentially the whole difference.
- **One machine, one session, two runs.** This is a spot check that the feature does
  what it says, not a benchmark. Your numbers will differ.

## Cross-check

The results were corroborated against Vivaldi's own Task Manager (`Shift+Esc`), which
reports memory independently of `ps`. The rows that disappear between the before and
after views are exactly the PIDs this script recorded as dying — two unrelated
measurement methods pointing at the same set of tabs. Those screenshots are not
included here, since tab titles reveal browsing history.

## License

MIT — do what you like with it.
