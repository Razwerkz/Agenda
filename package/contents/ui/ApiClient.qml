import QtQuick

QtObject {
    id: apiClient

    property int port: 49153
    readonly property string baseUrl: "http://127.0.0.1:" + port

    // The backend is local, so every call should answer quickly; a hung request
    // must not strand the UI forever. Long-lived flows (OAuth browser approval)
    // pass an explicit timeoutMs.
    readonly property int requestTimeoutMs: 15000

    function request(method, path, bodyObj, callback, timeoutMs) {
        var xhr = new XMLHttpRequest()
        var settled = false

        function finish(status, data) {
            if (settled) return
            settled = true
            if (callback) {
                callback(status, data)
            }
        }

        xhr.open(method, baseUrl + path, true)
        xhr.timeout = (timeoutMs !== undefined && timeoutMs > 0) ? timeoutMs : requestTimeoutMs

        xhr.setRequestHeader("Content-Type", "application/json; charset=utf-8")

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                var parsed = null
                if (xhr.responseText && xhr.responseText.length > 0) {
                    try {
                        parsed = JSON.parse(xhr.responseText)
                    } catch (e) {
                        parsed = { "error": "Invalid JSON response" }
                    }
                }
                finish(xhr.status, parsed)
            }
        }
        xhr.ontimeout = function() {
            finish(0, { "error": "Backend request timed out" })
        }
        xhr.onerror = function() {
            finish(0, { "error": "Backend request failed" })
        }

        if (bodyObj !== null && bodyObj !== undefined) {
            xhr.send(JSON.stringify(bodyObj))
        } else {
            xhr.send()
        }
    }
}
