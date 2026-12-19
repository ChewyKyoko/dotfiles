import QtQuick
import Quickshell
import Quickshell.Io
import "EmojiLogic.js" as Logic

Item {
    id: backend

    readonly property string emojiListPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/emojis.json"
    readonly property string recentsCachePath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell/recent_emojis.json"

    property var allItems: []
    property var filteredItems: []
    property var recentItems: []
    property var pendingRecents: []
    property string selectionBuffer: ""

    property var categories: ["All", "Recents"]
    property string currentCategory: "Recents"
    property string currentEmojiName: ""
    property string searchText: ""

    signal openMenuRequested
    signal closeMenuRequested

    property bool loadedOnce: false

    Connections {
        target: backend
        function onOpenMenuRequested() {
            if (!backend.loadedOnce) {
                backend.loadedOnce = true;
                updateEmojisProcess.running = true;
            }
        }
    }

    onCurrentCategoryChanged: triggerSearch()
    onSearchTextChanged: triggerSearch()

    function triggerSearch() {
        performSearch();
    }

    function performSearch() {
        let queryStr = backend.searchText.trim();
        let isSearching = queryStr !== "";
        let baseItems = (isSearching || backend.currentCategory === "All") ? backend.allItems : backend.recentItems;

        if (!isSearching) {
            backend.filteredItems = baseItems;
        } else {
            backend.filteredItems = Logic.filterEmojis(baseItems, queryStr);
        }
    }

    function saveRecentsToDisk() {
        let rawChars = backend.recentItems.map(function(item) { return item.emoji; });
        saveRecentsProcess.jsonString = JSON.stringify(rawChars);
        saveRecentsProcess.running = true;
    }

    function processSelection(emojiChar, isShift) {
        if (backend.pendingRecents.length > 100) {
            backend.pendingRecents.shift();
        }

        backend.pendingRecents.push(emojiChar);

        if (isShift) {
            selectionBuffer += emojiChar;
        } else {
            closeMenuRequested();
            copyToClipboard.selectedEmoji = selectionBuffer + emojiChar;
            copyToClipboard.running = true;
            selectionBuffer = "";
        }
    }

    function commitRecents() {
        if (backend.pendingRecents.length === 0)
            return;

        let updatedList = backend.recentItems;
        for (let i = 0; i < backend.pendingRecents.length; i++) {
            updatedList = Logic.updateRecents(backend.pendingRecents[i], backend.allItems, updatedList);
        }

        backend.recentItems = updatedList;
        backend.saveRecentsToDisk();
        backend.pendingRecents = [];

        if (backend.currentCategory === "Recents" && backend.searchText.trim() === "") {
            backend.filteredItems = backend.recentItems;
        }
    }

    function clearRecents() {
        backend.recentItems = [];
        backend.pendingRecents = [];
        backend.selectionBuffer = "";
        backend.saveRecentsToDisk();
        if (backend.searchText.trim() === "") {
            backend.filteredItems = [];
        }
    }

    function cycleCategory() {
        let idx = backend.categories.indexOf(backend.currentCategory);
        backend.currentCategory = backend.categories[(idx + 1) % backend.categories.length];
    }

    Process {
        id: updateEmojisProcess
        command: ["bash", Quickshell.shellPath("scripts/download_emojis.sh")]
        onRunningChanged: if (!running)
            fetchEmojis.running = true
    }

    Process {
        id: fetchEmojis
        command: ["cat", backend.emojiListPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let textBody = this.text.trim();
                    if (!textBody)
                        return;
                    backend.allItems = Logic.parseEmojiJson(textBody);
                    loadRecentsProcess.running = true;
                } catch (e) {
                    console.error("Failed to parse emoji list:", e);
                }
            }
        }
    }

    Process {
        id: loadRecentsProcess
        command: ["cat", backend.recentsCachePath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let savedChars = JSON.parse(this.text.trim() || "[]");
                    if (Array.isArray(savedChars)) {
                        var recentItems = [];
                        for (var ci = 0; ci < savedChars.length; ci++) {
                            var ch = savedChars[ci];
                            for (var ai = 0; ai < backend.allItems.length; ai++) {
                                if (backend.allItems[ai].emoji === ch) {
                                    recentItems.push(backend.allItems[ai]);
                                    break;
                                }
                            }
                        }
                        backend.recentItems = recentItems;
                    }
                } catch (e) {
                    console.error("Failed to parse recents:", e);
                }
                triggerSearch();
            }
        }
    }

    Process {
        id: saveRecentsProcess
        property string jsonString: "[]"
        command: ["bash", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2.tmp.$$" && mv "$2.tmp.$$" "$2"', "_", jsonString, backend.recentsCachePath]
    }

    Process {
        id: copyToClipboard
        property string selectedEmoji: ""
        command: ["bash", "-c", 'printf "%s" "$1" | wl-copy', "_", selectedEmoji]
        onRunningChanged: {
            if (!running && selectedEmoji !== "") {
                selectedEmoji = "";
            }
        }
    }

    IpcHandler {
        target: "emojiMenu"
        function toggle() {
            backend.openMenuRequested();
        }
    }
}
