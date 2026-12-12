import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: backend

    property string scriptPath: Quickshell.shellPath("scripts/cliphist-visual.sh")
    readonly property string pinnedCachePath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell/pinned_clips.json"
    readonly property string imageDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/cliphist"

    property var allItems: []
    property var filteredItems: []
    property var pinnedRaws: []
    property string searchText: ""
    property int currentTab: 0

    // Set by selectItem() when re-copying a pinned entry; consumed in fetchHistory
    property bool repinTopOnRefresh: false
    property string repinDisplayHint: ""

    signal openMenuRequested
    signal closeMenuRequested

    Component.onCompleted: loadPinnedProcess.running = true

    onSearchTextChanged: updateSearch()
    onCurrentTabChanged: updateSearch()

    // Keyed by cliphist's id, not the display preview. Previews are
    // truncated to 100 chars and collide often (e.g. Google Image copies).
    function pinKey(rawString) {
        let tabIndex = rawString.indexOf('\t');
        return tabIndex > -1 ? rawString.substring(0, tabIndex) : rawString;
    }

    function updateSearch() {
        let baseList = backend.currentTab === 0 ? backend.allItems : backend.allItems.filter(item => backend.pinnedRaws.includes(backend.pinKey(item.raw)));

        if (backend.searchText.trim() === "") {
            backend.filteredItems = baseList;
            return;
        }

        let query = backend.searchText.toLowerCase();
        backend.filteredItems = baseList.filter(function(item) {
            let str = item.display.toLowerCase();
            let i = 0, j = 0;
            while (i < str.length && j < query.length) {
                if (str[i] === query[j])
                    j++;
                i++;
            }
            return j === query.length;
        });
    }

    function togglePin(rawString) {
        let key = backend.pinKey(rawString);
        let index = backend.pinnedRaws.indexOf(key);
        if (index > -1) {
            backend.pinnedRaws.splice(index, 1);
        } else {
            backend.pinnedRaws.push(key);
        }
        backend.pinnedRaws = [...backend.pinnedRaws];

        savePinnedProcess.jsonString = JSON.stringify(backend.pinnedRaws);
        savePinnedProcess.running = true;

        // Only the Pinned tab's membership depends on pin state
        if (backend.currentTab === 1) {
            updateSearch();
        }
    }

    function selectItem(rawString) {
        // Re-copying gives this entry a new id and would drop its pin
        if (backend.pinnedRaws.includes(backend.pinKey(rawString))) {
            backend.repinTopOnRefresh = true;
            let tabIndex = rawString.indexOf('\t');
            backend.repinDisplayHint = tabIndex > -1 ? rawString.substring(tabIndex + 1) : "";
        }
        copyToClipboard.selectedItem = rawString;
        copyToClipboard.running = true;
    }

    function removeItem(rawString, itemId) {
        let pinIndex = backend.pinnedRaws.indexOf(backend.pinKey(rawString));
        if (pinIndex > -1) {
            backend.pinnedRaws.splice(pinIndex, 1);
            backend.pinnedRaws = [...backend.pinnedRaws];
            savePinnedProcess.jsonString = JSON.stringify(backend.pinnedRaws);
            savePinnedProcess.running = true;
        }

        // Splice locally instead of a full cliphist-visual.sh rescan.
        // Next menu open reconciles with the real state.
        backend.allItems = backend.allItems.filter(item => item.raw !== rawString);
        backend.updateSearch();

        deleteEntry.targetRaw = rawString;
        deleteEntry.targetId = itemId;
        deleteEntry.running = true;
    }

    function clearUnpinnedHistory() {
        let unpinnedRaws = backend.allItems.filter(item => !backend.pinnedRaws.includes(backend.pinKey(item.raw))).map(item => item.raw);
        if (unpinnedRaws.length === 0)
            return;

        backend.allItems = backend.allItems.filter(item => unpinnedRaws.indexOf(item.raw) === -1);
        backend.updateSearch();

        clearHistoryProcess.unpinnedJson = JSON.stringify(unpinnedRaws);
        clearHistoryProcess.running = true;
    }

    function triggerRefresh() {
        fetchHistory.running = true;
    }

    Process {
        id: savePinnedProcess
        property string jsonString: "[]"
        command: ["bash", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2.tmp.$$" && mv "$2.tmp.$$" "$2"', "_", jsonString, backend.pinnedCachePath]
    }

    Process {
        id: loadPinnedProcess
        command: ["cat", backend.pinnedCachePath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    backend.pinnedRaws = JSON.parse(this.text.trim() || "[]");
                } catch (e) {
                    backend.pinnedRaws = [];
                }
                backend.triggerRefresh();
            }
        }
    }

    Process {
        id: fetchHistory
        command: [backend.scriptPath]
        stdout: StdioCollector {
            id: fetchStdout
            waitForEnd: true
        }
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                console.warn("ClipboardBackend: history fetch failed (exit " + exitCode + ")");
                return;
            }
            backend.allItems = fetchStdout.text.split('\n').filter(function(line) { return line.trim() !== ""; }).map(function(line) {
                let parts = line.split('\t');
                return {
                    raw: parts[0] + '\t' + (parts[1] || ""),
                    display: parts[1] || "",
                    imagePath: parts[2] || ""
                };
            });

            let pinsBefore = JSON.stringify(backend.pinnedRaws);

            backend.pinnedRaws = backend.pinnedRaws.filter(pinnedKey => {
                return backend.allItems.some(item => backend.pinKey(item.raw) === pinnedKey);
            });

            if (backend.repinTopOnRefresh) {
                let top = backend.allItems[0];
                // Confirm it's actually the entry we copied, not something else
                if (top && top.display === backend.repinDisplayHint) {
                    let topKey = backend.pinKey(top.raw);
                    if (!backend.pinnedRaws.includes(topKey))
                        backend.pinnedRaws = [...backend.pinnedRaws, topKey];
                }
                backend.repinTopOnRefresh = false;
                backend.repinDisplayHint = "";
            }

            if (JSON.stringify(backend.pinnedRaws) !== pinsBefore) {
                savePinnedProcess.jsonString = JSON.stringify(backend.pinnedRaws);
                savePinnedProcess.running = true;
            }

            backend.updateSearch();
        }
    }

    Process {
        id: copyToClipboard
        property string selectedItem: ""
        command: ["bash", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "_", selectedItem]
        onRunningChanged: {
            if (!running && copyToClipboard.selectedItem !== "") {
                backend.closeMenuRequested();
                copyToClipboard.selectedItem = "";
            }
        }
    }

    Process {
        id: deleteEntry
        property string targetRaw: ""
        property string targetId: ""
        command: ["bash", "-c", 'printf "%s" "$1" | cliphist delete && rm -f "$3/$2".*', "_", targetRaw, targetId, backend.imageDir]
        onRunningChanged: {
            if (!running && targetRaw !== "") {
                targetRaw = "";
                targetId = "";
            }
        }
    }

    Process {
        id: clearHistoryProcess
        property string unpinnedJson: ""
        command: ["bash", "-c",
            'printf "%s" "$1" | jq -j \'.[] | . + "\\u0000"\' | ' +
            'while IFS= read -r -d \'\' line; do ' +
            'if [ -n "$line" ]; then ' +
            'printf "%s" "$line" | cliphist delete; ' +
            'id=${line%%$\'\\t\'*}; ' +
            'if [ -n "$id" ]; then rm -f "$2/$id".*; fi; ' +
            'fi; done',
            "_", unpinnedJson, backend.imageDir]
        onRunningChanged: {
            if (!running && unpinnedJson !== "") {
                unpinnedJson = "";
            }
        }
    }

    IpcHandler {
        target: "clipMenu"
        function toggle() {
            backend.openMenuRequested();
        }
    }
}
