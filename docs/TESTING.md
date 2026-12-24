# Testing

## Browser tests

### Requirements

- A packaged application in `dist/`
- Node.js with the `playwright` package
- Google Chrome 137 or later
- Linux, for the CPU measurements in `steps.mjs` and `profile.mjs`

### Running a test

    cd test
    npm install playwright
    WAITFOR=loaded node run.mjs edit.mjs

`run.mjs` starts a web server and a headless browser, waits for the application and runs the scenario. Screenshots are written to `test/shots`, downloads to `test/out`, and the browser log to `test/console.log`. Most scenarios do not verify their result automatically; check the log and the screenshots.

The scenarios click at fixed coordinates in a window of 1600x950 pixels. Changes to the layout of the main window may require new coordinates.

### Errors in the log

| Entry | Meaning |
|---|---|
| `PAGEERROR` | Uncaught JavaScript exception or WebAssembly trap |
| `HANG` | The page did not respond; followed by the stack of the main thread |
| `SCENARIO` | Error in the test scenario |
| `Aborted()` | The program was terminated |

### Scenarios

| Scenario | Subject | Variables |
|---|---|---|
| `start.mjs` | Start-up to the main window | |
| `import.mjs` | Import through the file picker | |
| `drop.mjs` | Dropping a file on the window; import of a large file | `BIG=<path>` |
| `edit.mjs` | Drag and drop to the timeline, playback | |
| `features.mjs` | Applying an effect | `FX=120,180` |
| `title.mjs` | Title editor | `STEP=1` |
| `render.mjs` | Rendering to MP4 | `CLICK=370,770 HANG=60000` |
| `persist.mjs` | Saving, reloading and reopening a project | `REOPEN=180,420` |
| `storage.mjs` | Import and storage logic of the host page. Writes `CHECK ok` or `CHECK FAIL` for each check. | |
| `save.mjs`, `keys.mjs`, `focus.mjs` | Keyboard input after drag and drop | |
| `steps.mjs` | List of actions | `STEPS`, `PRE=edit` |
| `profile.mjs` | CPU profile of idle worker threads | `DEBUGPORT=9333` |
| `plainhost.mjs` | Hosting without isolation headers. Run directly with `node plainhost.mjs`. | |

Variables with a value in the last column are required for the complete scenario.

### Variables of the test runner

| Variable | Meaning | Default |
|---|---|---|
| `CHROME` | Path of the browser | `/usr/bin/google-chrome` |
| `WAITFOR` | `loaded` waits until the application has been loaded | main window |
| `LIMIT` | Maximum waiting time for start-up in seconds | 150 |
| `HANG` | Time without a response before a hang is reported, in milliseconds | 15000 |
| `QUERY` | Query string for the page, for example `?memlimit=0.5` | |
| `DEBUGPORT` | Remote debugging port of the browser | |

### Actions of steps.mjs

Actions are separated by semicolons. `PRE=edit` imports two clips and adds one to the timeline first.

| Action | Description |
|---|---|
| `click x,y`, `dbl x,y`, `right x,y` | Click, double click, right click |
| `drag x1,y1,x2,y2` | Drag and drop |
| `key <key>`, `type <text>` | Keyboard input |
| `wait <ms>`, `until <text>` | Wait for a time, or for text in the log |
| `shot <name>` | Screenshot |
| `ls <directory>` | List a directory of the virtual file system and the number of running and spare workers |
| `cpu <ms>` | Measure the CPU time of the worker threads |
| `js <expression>` | Evaluate a JavaScript expression in the page |
| `reload` | Reload the page |

## Function signature check

`scripts/check-signatures.py` detects functions that are called through a pointer with a different signature. It requires a completed build.

| Command | Method | Duration |
|---|---|---|
| `table` | Reads the object files of the final link. Reports functions whose signature is not used by any indirect call, symbols that are looked up by name and have an unexpected signature, and direct calls that differ from the definition. | Seconds |
| `casts [component ...]` | Runs the compiler front end with strict diagnostics for function pointer conversions. Reports conversions that change the WebAssembly signature. | Several hours for all components |
| `erased component ...` | Lists conversions between functions and `void*`. The results have to be reviewed manually. | Minutes per component |

Component names correspond to the directories in `build/`, for example `mlt`, `ffmpeg` or `kf-kio`. After changing a library, run `table`, and run the other commands for that library.

With `SUSPECTS=1`, `casts` skips C++ files that do not contain a possible cast. `MINUTES=<n>` limits the duration; the next run continues where the previous one stopped.

### Limitations

- `table` cannot detect a mismatch if another indirect call in the program uses the signature of the function.
- `casts` compares conversions to and from the generic type `void (*)(void)` for each component as a whole, not for each function.

### Results for this version

| Check | Scope | Findings |
|---|---|---|
| `casts` | 6047 source files; Qt and most of KDE Frameworks with `SUSPECTS=1` | 2, corrected |
| `erased` | All components | 1, corrected |
| `table`, lookup by name | 1526 functions | None |
| `table`, direct calls and function addresses | 8479 object files | None |

The findings are listed in the [changelog](../CHANGELOG.md).
