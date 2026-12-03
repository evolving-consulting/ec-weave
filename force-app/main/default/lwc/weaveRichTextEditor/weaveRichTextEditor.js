import { LightningElement, api } from 'lwc';

// Never rendered into the editor DOM: executable or document-level markup.
const STRIPPED_TAGS = ['script', 'iframe', 'object', 'embed', 'link', 'meta', 'base', 'style', 'noscript', 'form'];
const UNSAFE_URL = /^\s*(javascript|vbscript|data\s*:\s*text\/html)/i;

/**
 * WYSIWYG editor that edits the existing HTML in place.
 *
 * lightning-input-rich-text only keeps a small tag/attribute whitelist, so HTML-authored
 * content (tables, styled divs, layout markup) is stripped the moment it is edited. This
 * editor works on the real DOM, so untouched markup survives every edit.
 *
 * API mirrors lightning-input-rich-text: value, label, placeholder, disabled, required,
 * insertTextAtCursor(text), and a `change` event with detail.value.
 */
export default class WeaveRichTextEditor extends LightningElement {
    @api label;
    @api placeholder;
    @api required = false;
    @api disabled = false;

    _value = '';
    _lastEmitted = null;
    _needsSync = true;
    _savedRange = null;

    @api
    get value() {
        return this._value;
    }
    set value(v) {
        this._value = v || '';
        if (this._value !== this._lastEmitted) this._needsSync = true;
    }

    get editable() {
        return this.disabled ? 'false' : 'true';
    }

    get ariaLabel() {
        return this.label || 'Rich text editor';
    }

    get wrapperClass() {
        return 'rte' + (this.disabled ? ' rte_disabled' : '');
    }

    get editorEl() {
        return this.template.querySelector('.rte-editor');
    }

    renderedCallback() {
        this.syncFromValue(false);
    }

    /** Pushes `value` into the DOM. Skipped while the user is typing so the caret is never reset. */
    syncFromValue(force) {
        if (!this._needsSync) return;
        const el = this.editorEl;
        if (!el) return;
        if (!force && this.template.activeElement === el) return;
        // eslint-disable-next-line @lwc/lwc/no-inner-html
        if (el.innerHTML !== this._value) el.innerHTML = sanitize(this._value);
        this._needsSync = false;
        this._savedRange = null;
    }

    @api
    insertTextAtCursor(text) {
        const el = this.editorEl;
        if (!el || this.disabled || !text) return;
        el.focus();
        const selection = window.getSelection ? window.getSelection() : null;
        let range = this._savedRange;
        if (!range || !el.contains(range.commonAncestorContainer)) {
            range = document.createRange();
            range.selectNodeContents(el);
            range.collapse(false);
        }
        range.deleteContents();
        const node = document.createTextNode(text);
        range.insertNode(node);
        range.setStartAfter(node);
        range.collapse(true);
        if (selection) {
            selection.removeAllRanges();
            selection.addRange(range);
        }
        this._savedRange = range.cloneRange();
        this.emitChange();
    }

    /** Alias kept for callers written against lightning-input-rich-text. */
    @api
    setRangeText(text) {
        this.insertTextAtCursor(text);
    }

    /**
     * Inserts markup (not text) at the caret — insertTextAtCursor creates a text node, so it
     * cannot produce an element such as a page-break div. Sanitized on the way in.
     */
    @api
    insertHtmlAtCursor(html) {
        const el = this.editorEl;
        if (!el || this.disabled || !html) return;
        el.focus();
        const selection = window.getSelection ? window.getSelection() : null;
        let range = this._savedRange;
        if (!range || !el.contains(range.commonAncestorContainer)) {
            range = document.createRange();
            range.selectNodeContents(el);
            range.collapse(false);
        }
        range.deleteContents();
        const fragment = range.createContextualFragment(sanitize(html));
        const lastNode = fragment.lastChild;
        range.insertNode(fragment);
        if (lastNode) {
            range.setStartAfter(lastNode);
            range.collapse(true);
        }
        if (selection) {
            selection.removeAllRanges();
            selection.addRange(range);
        }
        this._savedRange = range.cloneRange();
        this.emitChange();
    }

    preventBlur(event) {
        // Keep the editor's selection when a toolbar button is pressed
        event.preventDefault();
    }

    handleCommand(event) {
        if (this.disabled) return;
        const cmd = event.currentTarget.dataset.cmd;
        const el = this.editorEl;
        if (!el) return;
        el.focus();
        this.restoreSelection();
        let arg = null;
        if (cmd === 'createLink') {
            // eslint-disable-next-line no-alert
            arg = window.prompt('Link URL', 'https://');
            if (!arg || UNSAFE_URL.test(arg)) return;
        }
        try {
            document.execCommand(cmd, false, arg);
        } catch {
            // Command unsupported in this browser; content is unchanged
            return;
        }
        this.saveSelection();
        this.emitChange();
    }

    handleInput() {
        this.saveSelection();
        this.emitChange();
    }

    handleBlur() {
        this.saveSelection();
        // Apply any value pushed by the parent while the user was typing
        this.syncFromValue(true);
    }

    saveSelection() {
        const el = this.editorEl;
        const selection = window.getSelection ? window.getSelection() : null;
        if (!el || !selection || selection.rangeCount === 0) return;
        const range = selection.getRangeAt(0);
        if (el.contains(range.commonAncestorContainer)) this._savedRange = range.cloneRange();
    }

    restoreSelection() {
        const selection = window.getSelection ? window.getSelection() : null;
        if (!selection || !this._savedRange) return;
        selection.removeAllRanges();
        selection.addRange(this._savedRange);
    }

    emitChange() {
        const el = this.editorEl;
        if (!el) return;
        // eslint-disable-next-line @lwc/lwc/no-inner-html
        const html = el.innerHTML;
        this._value = html;
        this._lastEmitted = html;
        this.dispatchEvent(new CustomEvent('change', { detail: { value: html } }));
    }
}

/** Removes executable markup before it touches the live DOM. Everything else is kept verbatim. */
function sanitize(html) {
    if (!html || typeof DOMParser === 'undefined') return html || '';
    const doc = new DOMParser().parseFromString('<body>' + html + '</body>', 'text/html');
    STRIPPED_TAGS.forEach(tag => {
        doc.body.querySelectorAll(tag).forEach(n => n.remove());
    });
    doc.body.querySelectorAll('*').forEach(node => {
        Array.from(node.attributes).forEach(attr => {
            const name = attr.name.toLowerCase();
            if (name.startsWith('on') || name === 'srcdoc') {
                node.removeAttribute(attr.name);
            } else if ((name === 'href' || name === 'src' || name === 'action' || name === 'formaction') && UNSAFE_URL.test(attr.value)) {
                node.removeAttribute(attr.name);
            }
        });
    });
    // eslint-disable-next-line @lwc/lwc/no-inner-html
    return doc.body.innerHTML;
}
