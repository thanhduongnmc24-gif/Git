import Foundation

enum BrowserScripts {
    /// Desktop Safari User-Agent (matches WKWebView's real WebKit 605.1.15 engine so Google Sign-In works cleanly in Desktop mode)
    static let desktopSafariUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// Desktop Chrome User-Agent (macOS Chrome 131)
    static let desktopChromeUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    /// Mobile Safari User-Agent (so Google Sign-In also works in Mobile mode)
    static let mobileSafariUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// Domains where Google blocks spoofed Chrome UAs inside WKWebView
    static func requiresNativeSafariUA(for url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return host == "accounts.google.com"
            || host.hasSuffix(".accounts.google.com")
            || host == "accounts.youtube.com"
            || host == "myaccount.google.com"
            || host == "gds.google.com"
    }

    /// Forces a real Desktop viewport width (e.g. 1280px) so responsive desktop web apps
    /// like Cloudflare Dashboard, VS Code Web, GitHub, etc. render their full desktop layout
    /// instead of a 390px mobile layout.
    static func desktopViewportScript(width: Int, lockAutoZoom: Bool = true) -> String {
        let lockFlag = lockAutoZoom ? "true" : "false"
        return """
        (function() {
            window.__cdDesktopViewportWidth = \(width);
            window.__cdLockAutoZoom = \(lockFlag);

            function applyAntiAutoZoomCSS() {
                var head = document.head || document.documentElement;
                if (!head) return;
                var style = document.getElementById('cd-anti-autozoom-style');
                if (!style) {
                    style = document.createElement('style');
                    style.id = 'cd-anti-autozoom-style';
                    head.appendChild(style);
                }
                if (window.__cdLockAutoZoom) {
                    var z = parseFloat(document.documentElement.style.zoom || '1') || 1;
                    var safePx = Math.ceil(16 / Math.max(0.25, z));
                    style.textContent =
                        'html, body { -webkit-text-size-adjust: 100% !important; touch-action: manipulation; }' +
                        '.monaco-editor textarea.inputarea { font-size: ' + safePx + 'px !important; }';
                } else {
                    style.textContent = '';
                }
            }

            function applyDesktopViewport() {
                var w = window.__cdDesktopViewportWidth;
                if (!w) return;
                var head = document.head || document.documentElement;
                if (!head) return;
                var meta = document.querySelector('meta[name="viewport"]');
                if (!meta) {
                    meta = document.createElement('meta');
                    meta.name = 'viewport';
                    head.appendChild(meta);
                }
                var screenW = Math.min(window.screen.width || 390, window.screen.height || 844);
                var fitScale = Math.max(0.2, Math.min(1.0, screenW / w)).toFixed(4);
                var desired = window.__cdLockAutoZoom
                    ? ('width=' + w + ', initial-scale=' + fitScale + ', minimum-scale=' + fitScale + ', maximum-scale=' + fitScale + ', user-scalable=no')
                    : ('width=' + w + ', minimum-scale=0.2, maximum-scale=5.0, user-scalable=yes');
                if (meta.getAttribute('content') !== desired) {
                    meta.setAttribute('content', desired);
                }
                applyAntiAutoZoomCSS();
            }

            applyDesktopViewport();
            if (!window.__cdViewportObserverInstalled) {
                window.__cdViewportObserverInstalled = true;
                document.addEventListener('DOMContentLoaded', applyDesktopViewport);
                window.addEventListener('load', applyDesktopViewport);
                if (typeof MutationObserver !== 'undefined' && document.documentElement) {
                    var obs = new MutationObserver(function() {
                        if (!window.__cdDesktopViewportWidth) return;
                        var meta = document.querySelector('meta[name="viewport"]');
                        var expected = 'width=' + window.__cdDesktopViewportWidth;
                        if (!meta || !meta.getAttribute('content') || meta.getAttribute('content').indexOf(expected) === -1) {
                            applyDesktopViewport();
                        }
                    });
                    obs.observe(document.documentElement, {
                        childList: true,
                        subtree: true,
                        attributes: true,
                        attributeFilter: ['content']
                    });
                }
            }
        })();
        """
    }

    /// Restores normal mobile viewport when Desktop mode is turned off.
    static let mobileViewportScript = """
    (function() {
        window.__cdDesktopViewportWidth = 0;
        var meta = document.querySelector('meta[name="viewport"]');
        if (meta) {
            meta.setAttribute('content', 'width=device-width, initial-scale=1.0');
        }
    })();
    """

    /// Injected at document start: tracks the last focused editable element and its selection range
    /// so native iOS toolbar buttons (Ctrl+A / Ctrl+C / Ctrl+V / Ctrl+X / Ctrl+Z) work seamlessly
    /// even if tapping a SwiftUI button briefly blurs the WKWebView input.
    static let focusTrackerScript = """
    (function() {
        if (window.__chromeDeskInstalled) return;
        window.__chromeDeskInstalled = true;
        window.__cdLastEditable = null;
        window.__cdLastEditableTime = 0;
        window.__cdLastSelStart = null;
        window.__cdLastSelEnd = null;
        window.__cdLastRange = null;

        function isEditable(el) {
            if (!el || el.nodeType !== 1) return false;
            var tag = el.tagName ? el.tagName.toUpperCase() : '';
            if (tag === 'TEXTAREA') return !el.readOnly && !el.disabled;
            if (tag === 'INPUT') {
                var type = (el.type || 'text').toLowerCase();
                var editableTypes = ['text', 'search', 'url', 'tel', 'email', 'password', 'number'];
                return editableTypes.indexOf(type) !== -1 && !el.readOnly && !el.disabled;
            }
            if (el.isContentEditable) return true;
            return false;
        }

        function recordEditable(el) {
            if (!isEditable(el)) return;
            window.__cdLastEditable = el;
            window.__cdLastEditableTime = Date.now();
            try {
                if (typeof el.selectionStart === 'number') {
                    window.__cdLastSelStart = el.selectionStart;
                    window.__cdLastSelEnd = el.selectionEnd;
                }
            } catch (e) {}
        }

        document.addEventListener('focusin', function(e) {
            recordEditable(e.target);
        }, true);

        document.addEventListener('click', function(e) {
            if (isEditable(e.target)) {
                recordEditable(e.target);
            } else if (e.target && e.target.closest && e.target.closest('[contenteditable="true"]')) {
                recordEditable(e.target.closest('[contenteditable="true"]'));
            }
        }, true);

        document.addEventListener('selectionchange', function() {
            var active = document.activeElement;
            if (isEditable(active)) {
                recordEditable(active);
            }
            try {
                var sel = window.getSelection();
                if (sel && sel.rangeCount > 0) {
                    window.__cdLastRange = sel.getRangeAt(0).cloneRange();
                }
            } catch (e) {}
        }, true);

        window.__cdGetTargetEditable = function() {
            var active = document.activeElement;
            if (isEditable(active)) return active;
            if (window.__cdLastEditable && document.contains(window.__cdLastEditable)) {
                if (Date.now() - window.__cdLastEditableTime < 60000) {
                    return window.__cdLastEditable;
                }
            }
            return null;
        };

        window.__cdIsMonacoTarget = function(el) {
            if (!el) return false;
            return (el.classList && el.classList.contains('inputarea'))
                || (el.closest && !!el.closest('.monaco-editor'));
        };
    })();
    """

    /// Ctrl+A: Selects all inside Monaco/VS Code Web, active input/contenteditable, OR entire page body.
    static let selectAllScript = """
    (function() {
        var el = window.__cdGetTargetEditable ? window.__cdGetTargetEditable() : document.activeElement;
        var active = document.activeElement;

        // 1. Monaco / VS Code Web Editor (e.g. Cloudflare Workers Quick Edit)
        if ((window.monaco && window.monaco.editor && typeof window.monaco.editor.getEditors === 'function') || (el && window.__cdIsMonacoTarget && window.__cdIsMonacoTarget(el))) {
            try {
                if (window.monaco && window.monaco.editor && typeof window.monaco.editor.getEditors === 'function') {
                    var editors = window.monaco.editor.getEditors();
                    if (editors && editors.length > 0) {
                        var ed = editors[0];
                        ed.focus();
                        var model = ed.getModel();
                        if (model) {
                            ed.setSelection(model.getFullModelRange());
                            return JSON.stringify({ scope: 'editor', length: model.getValue().length });
                        }
                    }
                }
                var target = el || document.querySelector('.monaco-editor textarea.inputarea');
                if (target) {
                    target.focus();
                    // On macOS Safari UA, VS Code Web binds Select All to Meta+A (Cmd+A)
                    var ev = new KeyboardEvent('keydown', {
                        key: 'a', code: 'KeyA', keyCode: 65, which: 65,
                        metaKey: true, ctrlKey: false, bubbles: true, cancelable: true
                    });
                    target.dispatchEvent(ev);
                    return JSON.stringify({ scope: 'editor', length: (target.value || '').length });
                }
            } catch (e) {}
        }

        var useEditable = el && (active === el || (Date.now() - (window.__cdLastEditableTime || 0) < 15000));

        if (useEditable) {
            try {
                el.focus();
                var tag = el.tagName ? el.tagName.toUpperCase() : '';
                if (tag === 'INPUT' || tag === 'TEXTAREA') {
                    var len = (el.value || '').length;
                    el.select();
                    if (typeof el.setSelectionRange === 'function') {
                        el.setSelectionRange(0, len);
                    }
                    window.__cdLastSelStart = 0;
                    window.__cdLastSelEnd = len;
                    return JSON.stringify({ scope: 'input', length: len });
                } else if (el.isContentEditable) {
                    var range = document.createRange();
                    range.selectNodeContents(el);
                    var sel = window.getSelection();
                    sel.removeAllRanges();
                    sel.addRange(range);
                    window.__cdLastRange = range.cloneRange();
                    return JSON.stringify({ scope: 'editor', length: (sel.toString() || '').length });
                }
            } catch (e) {}
        }

        // Select entire page body like desktop Ctrl+A
        try {
            var bodyRange = document.createRange();
            bodyRange.selectNodeContents(document.body);
            var pageSel = window.getSelection();
            pageSel.removeAllRanges();
            pageSel.addRange(bodyRange);
            window.__cdLastRange = bodyRange.cloneRange();
            return JSON.stringify({ scope: 'page', length: (pageSel.toString() || '').length });
        } catch (e) {
            return JSON.stringify({ scope: 'error', length: 0 });
        }
    })();
    """

    /// Ctrl+C: Returns currently selected text (from Monaco, input/textarea, or page selection).
    static let copySelectionScript = """
    (function() {
        try {
            if (window.monaco && window.monaco.editor && typeof window.monaco.editor.getEditors === 'function') {
                var editors = window.monaco.editor.getEditors();
                if (editors && editors.length > 0) {
                    var ed = editors[0];
                    var model = ed.getModel();
                    var selRange = ed.getSelection();
                    if (model && selRange && !selRange.isEmpty()) {
                        return model.getValueInRange(selRange);
                    }
                }
            }
            var active = document.activeElement;
            if (active && (active.tagName === 'INPUT' || active.tagName === 'TEXTAREA')) {
                var start = active.selectionStart;
                var end = active.selectionEnd;
                if (typeof start === 'number' && typeof end === 'number' && end > start) {
                    return active.value.substring(start, end);
                }
            }
            var sel = window.getSelection();
            var text = sel ? sel.toString() : '';
            if (text && text.length > 0) {
                return text;
            }
            var last = window.__cdLastEditable;
            if (last && (last.tagName === 'INPUT' || last.tagName === 'TEXTAREA')) {
                var s = window.__cdLastSelStart;
                var e = window.__cdLastSelEnd;
                if (typeof s === 'number' && typeof e === 'number' && e > s) {
                    return (last.value || '').substring(s, e);
                }
            }
            return '';
        } catch (err) {
            return '';
        }
    })();
    """

    /// One-tap Copy All (Ctrl+A + Ctrl+C): copies full text of Monaco editor, focused input/editor, or entire page innerText.
    static let copyAllScript = """
    (function() {
        // 1. Direct Monaco model read (lossless even for large files)
        try {
            if (window.monaco && window.monaco.editor && typeof window.monaco.editor.getModels === 'function') {
                var models = window.monaco.editor.getModels();
                if (models && models.length > 0) {
                    var code = models[0].getValue();
                    if (code && code.length > 0) {
                        return JSON.stringify({ scope: 'editor', text: code });
                    }
                }
            }
        } catch (e) {}

        var el = window.__cdGetTargetEditable ? window.__cdGetTargetEditable() : null;
        var active = document.activeElement;
        var useEditable = el && (active === el || (Date.now() - (window.__cdLastEditableTime || 0) < 10000));

        if (useEditable) {
            try {
                el.focus();
                var tag = el.tagName ? el.tagName.toUpperCase() : '';
                if (tag === 'INPUT' || tag === 'TEXTAREA') {
                    var val = el.value || '';
                    el.select();
                    if (typeof el.setSelectionRange === 'function') {
                        el.setSelectionRange(0, val.length);
                    }
                    return JSON.stringify({ scope: 'input', text: val });
                } else if (el.isContentEditable) {
                    var range = document.createRange();
                    range.selectNodeContents(el);
                    var sel = window.getSelection();
                    sel.removeAllRanges();
                    sel.addRange(range);
                    return JSON.stringify({ scope: 'editor', text: el.innerText || sel.toString() || '' });
                }
            } catch (e) {}
        }

        try {
            var bodyRange = document.createRange();
            bodyRange.selectNodeContents(document.body);
            var pageSel = window.getSelection();
            pageSel.removeAllRanges();
            pageSel.addRange(bodyRange);
            var fullText = document.body.innerText || pageSel.toString() || '';
            return JSON.stringify({ scope: 'page', text: fullText });
        } catch (e) {
            return JSON.stringify({ scope: 'error', text: '' });
        }
    })();
    """

    /// Ctrl+V: Pastes native clipboard text into Monaco/VS Code Web, input, textarea, or contenteditable.
    static func pasteScript(text: String) -> String {
        let encoded: String
        if let data = try? JSONSerialization.data(withJSONObject: [text]),
           let json = String(data: data, encoding: .utf8) {
            encoded = json
        } else {
            let escaped = text
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\r", with: "\\r")
            encoded = "[\"\(escaped)\"]"
        }

        return """
        (function() {
            var pasteText = (\(encoded))[0];
            var el = window.__cdGetTargetEditable ? window.__cdGetTargetEditable() : document.activeElement;
            if (!el || el === document.body || el === document.documentElement) {
                var monacoInput = document.querySelector('.monaco-editor textarea.inputarea');
                if (monacoInput) el = monacoInput;
            }
            if (!el || el === document.body || el === document.documentElement) {
                return JSON.stringify({ ok: false, reason: 'no_target' });
            }

            try {
                el.focus();

                // Monaco / VS Code Web paste via ClipboardEvent first
                if (window.__cdIsMonacoTarget && window.__cdIsMonacoTarget(el)) {
                    try {
                        var dt = new DataTransfer();
                        dt.setData('text/plain', pasteText);
                        var pasteEv = new ClipboardEvent('paste', {
                            clipboardData: dt,
                            bubbles: true,
                            cancelable: true
                        });
                        el.dispatchEvent(pasteEv);
                        return JSON.stringify({ ok: true, target: 'editor' });
                    } catch (e) {}
                }

                var tag = el.tagName ? el.tagName.toUpperCase() : '';

                if (tag === 'INPUT' || tag === 'TEXTAREA') {
                    var start = typeof el.selectionStart === 'number' ? el.selectionStart : (window.__cdLastSelStart ?? (el.value || '').length);
                    var end = typeof el.selectionEnd === 'number' ? el.selectionEnd : (window.__cdLastSelEnd ?? start);
                    if (typeof el.setSelectionRange === 'function') {
                        el.setSelectionRange(start, end);
                    }

                    var beforeVal = el.value || '';
                    var inserted = false;
                    try {
                        inserted = document.execCommand('insertText', false, pasteText);
                    } catch (e) { inserted = false; }

                    if (!inserted || el.value === beforeVal) {
                        var newVal = beforeVal.slice(0, start) + pasteText + beforeVal.slice(end);
                        var proto = tag === 'TEXTAREA' ? window.HTMLTextAreaElement.prototype : window.HTMLInputElement.prototype;
                        var setter = Object.getOwnPropertyDescriptor(proto, 'value');
                        if (setter && setter.set) {
                            setter.set.call(el, newVal);
                        } else {
                            el.value = newVal;
                        }
                        var caret = start + pasteText.length;
                        if (typeof el.setSelectionRange === 'function') {
                            el.setSelectionRange(caret, caret);
                        }
                        el.dispatchEvent(new Event('input', { bubbles: true, cancelable: true }));
                        el.dispatchEvent(new Event('change', { bubbles: true }));
                    }
                    window.__cdLastSelStart = el.selectionStart;
                    window.__cdLastSelEnd = el.selectionEnd;
                    return JSON.stringify({ ok: true, target: 'input' });
                }

                if (el.isContentEditable) {
                    var sel = window.getSelection();
                    if ((!sel || sel.rangeCount === 0) && window.__cdLastRange) {
                        sel.removeAllRanges();
                        sel.addRange(window.__cdLastRange);
                    }
                    var ok = false;
                    try {
                        ok = document.execCommand('insertText', false, pasteText);
                    } catch (e) { ok = false; }

                    if (!ok) {
                        var range = (sel && sel.rangeCount > 0) ? sel.getRangeAt(0) : document.createRange();
                        range.deleteContents();
                        var textNode = document.createTextNode(pasteText);
                        range.insertNode(textNode);
                        range.setStartAfter(textNode);
                        range.collapse(true);
                        sel.removeAllRanges();
                        sel.addRange(range);
                        el.dispatchEvent(new Event('input', { bubbles: true }));
                    }
                    return JSON.stringify({ ok: true, target: 'editor' });
                }

                return JSON.stringify({ ok: false, reason: 'not_editable' });
            } catch (err) {
                return JSON.stringify({ ok: false, reason: String(err) });
            }
        })();
        """
    }

    /// Ctrl+X: Cuts selected text from active/last editable element and returns the cut string.
    static let cutSelectionScript = """
    (function() {
        var el = window.__cdGetTargetEditable ? window.__cdGetTargetEditable() : document.activeElement;
        if (!el) return JSON.stringify({ ok: false, text: '' });

        try {
            el.focus();
            var tag = el.tagName ? el.tagName.toUpperCase() : '';
            if (tag === 'INPUT' || tag === 'TEXTAREA') {
                var start = typeof el.selectionStart === 'number' ? el.selectionStart : (window.__cdLastSelStart ?? 0);
                var end = typeof el.selectionEnd === 'number' ? el.selectionEnd : (window.__cdLastSelEnd ?? 0);
                if (end <= start) return JSON.stringify({ ok: false, text: '' });
                var cutText = (el.value || '').substring(start, end);
                var newVal = (el.value || '').slice(0, start) + (el.value || '').slice(end);
                var proto = tag === 'TEXTAREA' ? window.HTMLTextAreaElement.prototype : window.HTMLInputElement.prototype;
                var setter = Object.getOwnPropertyDescriptor(proto, 'value');
                if (setter && setter.set) {
                    setter.set.call(el, newVal);
                } else {
                    el.value = newVal;
                }
                if (typeof el.setSelectionRange === 'function') {
                    el.setSelectionRange(start, start);
                }
                el.dispatchEvent(new Event('input', { bubbles: true }));
                el.dispatchEvent(new Event('change', { bubbles: true }));
                return JSON.stringify({ ok: true, text: cutText });
            }

            if (el.isContentEditable) {
                var sel = window.getSelection();
                var text = sel ? sel.toString() : '';
                if (!text) return JSON.stringify({ ok: false, text: '' });
                document.execCommand('delete', false, null);
                return JSON.stringify({ ok: true, text: text });
            }

            return JSON.stringify({ ok: false, text: '' });
        } catch (err) {
            return JSON.stringify({ ok: false, text: '' });
        }
    })();
    """

    /// Ctrl+Z: Undo inside Monaco/VS Code Web or active/last editable element.
    static let undoScript = """
    (function() {
        var el = window.__cdGetTargetEditable ? window.__cdGetTargetEditable() : document.activeElement;
        if (el && el.focus) {
            try { el.focus(); } catch (e) {}
        }
        if (el && window.__cdIsMonacoTarget && window.__cdIsMonacoTarget(el)) {
            try {
                var ev = new KeyboardEvent('keydown', {
                    key: 'z', code: 'KeyZ', keyCode: 90, which: 90,
                    metaKey: true, ctrlKey: false, bubbles: true, cancelable: true
                });
                el.dispatchEvent(ev);
                return 'ok';
            } catch (e) {}
        }
        try {
            var ok = document.execCommand('undo', false, null);
            return ok ? 'ok' : 'noop';
        } catch (e) {
            return 'error';
        }
    })();
    """

    /// Apply zoom scale on iOS WKWebView via CSS zoom.
    static func zoomScript(scale: Double) -> String {
        let clamped = max(0.3, min(2.0, scale))
        return """
        (function() {
            document.documentElement.style.zoom = '\(clamped)';
            var style = document.getElementById('cd-anti-autozoom-style');
            if (style && window.__cdLockAutoZoom) {
                var safePx = Math.ceil(16 / Math.max(0.25, \(clamped)));
                style.textContent =
                    'html, body { -webkit-text-size-adjust: 100% !important; touch-action: manipulation; }' +
                    '.monaco-editor textarea.inputarea { font-size: ' + safePx + 'px !important; }';
            }
        })();
        """
    }

    /// Find text in page (Ctrl+F).
    static func findInPageScript(query: String, backward: Bool) -> String {
        let encoded: String
        if let data = try? JSONSerialization.data(withJSONObject: [query]),
           let json = String(data: data, encoding: .utf8) {
            encoded = json
        } else {
            encoded = "[\"\"]"
        }
        let dir = backward ? "true" : "false"
        return """
        (function() {
            var q = (\(encoded))[0];
            if (!q) return false;
            return window.find(q, false, \(dir), true, false, false, false);
        })();
        """
    }
}
