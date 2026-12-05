.pragma library

/*
 * Thin XMLHttpRequest wrapper shared by every provider module (geocoders,
 * routers). Adapted from NzbSail's Http.js.
 *
 * Things it deliberately does NOT do, because QML's XHR cannot:
 *   - set User-Agent: Qt's XHR refuses it as a forbidden header. OSM's
 *     services require an identifying one, so the C++ network factory
 *     (src/networkfactory.cpp) sets it on every request, tiles included.
 *   - HTTP caching: the same factory installs a QNetworkDiskCache, which
 *     honours the servers' Cache-Control as the tile usage policy demands.
 */

var DEFAULT_TIMEOUT = 15000

function joinUrl(base, path) {
    if (!base) return path
    var b = String(base).replace(/\/+$/, "")
    var p = String(path || "")
    if (p.length && p.charAt(0) !== "/") p = "/" + p
    return b + p
}

function withQuery(url, params) {
    if (!params) return url
    var parts = []
    for (var k in params) {
        var v = params[k]
        if (v === undefined || v === null || v === "") continue
        if (v instanceof Array) {
            for (var i = 0; i < v.length; i++)
                parts.push(encodeURIComponent(k) + "=" + encodeURIComponent(v[i]))
        } else {
            parts.push(encodeURIComponent(k) + "=" + encodeURIComponent(v))
        }
    }
    if (!parts.length) return url
    return url + (url.indexOf("?") === -1 ? "?" : "&") + parts.join("&")
}

/*
 * request(opts, onOk, onErr)
 *   opts: { url | (base + path), params, method, body (JSON), headers,
 *           timeout, raw (pass responseText through) }
 *   onOk(data, xhr), onErr({status, message, url, body})
 * Returns a handle with cancel(): a search box fires a request per keystroke
 * and must be able to drop the stale ones.
 */
function request(opts, onOk, onErr) {
    var url = withQuery(opts.url || joinUrl(opts.base, opts.path), opts.params)
    var method = opts.method || (opts.body !== undefined ? "POST" : "GET")
    var xhr = new XMLHttpRequest()
    var settled = false

    function fail(status, message, body) {
        if (settled) return
        settled = true
        if (onErr) onErr({ status: status, message: message, url: url, body: body })
    }

    // XMLHttpRequest.timeout is unreliable in Qt 5.6's QML engine; drive it
    // with a timer from the injected factory.
    // abort() runs onreadystatechange synchronously with status 0, so the
    // reason has to be settled first or a timeout reads "Cannot reach server".
    var timer = _startTimer(opts.timeout || DEFAULT_TIMEOUT, function () {
        fail(0, qsTr("Timed out"))
        try { xhr.abort() } catch (e) {}
    })

    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE) return
        _stopTimer(timer)
        if (settled) return
        var status = xhr.status
        if (status >= 200 && status < 300) {
            if (opts.raw) { settled = true; if (onOk) onOk(xhr.responseText, xhr); return }
            var data
            try {
                data = xhr.responseText ? JSON.parse(xhr.responseText) : {}
            } catch (e) {
                fail(status, qsTr("Malformed response") + ": " + String(e))
                return
            }
            settled = true
            if (onOk) onOk(data, xhr)
        } else {
            // Routers explain failures in the body ("No path could be
            // found"), which is far more useful to show than "HTTP 400".
            var body = null
            try { body = xhr.responseText ? JSON.parse(xhr.responseText) : null } catch (e2) {}
            if (status === 0) fail(0, qsTr("Cannot reach server"), body)
            else if (status === 429) fail(status, qsTr("The server is busy (rate limited); try again shortly"), body)
            else fail(status, "HTTP " + status, body)
        }
    }

    xhr.open(method, url)
    xhr.setRequestHeader("Accept", "application/json")
    var headers = opts.headers || {}
    for (var h in headers) xhr.setRequestHeader(h, headers[h])
    var payload = null
    if (opts.body !== undefined && opts.body !== null) {
        xhr.setRequestHeader("Content-Type", "application/json")
        payload = typeof opts.body === "string" ? opts.body : JSON.stringify(opts.body)
    }
    xhr.send(payload)

    return {
        cancel: function () {
            if (settled) return
            settled = true
            _stopTimer(timer)
            try { xhr.abort() } catch (e) {}
        }
    }
}

/* .pragma library code has no QML context to create timers in; the Backend
 * singleton installs a factory at startup (and the tests install their own). */
var _timerFactory = null
function installTimerFactory(fn) { _timerFactory = fn }
function _startTimer(ms, cb) { return _timerFactory ? _timerFactory(ms, cb) : null }
function _stopTimer(t) { if (t && t.stop) { t.stop(); if (t.destroy) t.destroy() } }
