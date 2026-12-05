import { LightningElement, api, track } from 'lwc';

const STRIPPED_TAGS = ['script', 'iframe', 'object', 'embed', 'link', 'meta', 'base', 'style', 'noscript', 'form'];
const UNSAFE_URL = /^\s*(javascript|vbscript|data\s*:\s*text\/html)/i;

const FONT_OPTIONS = [
    { label: 'Arial', value: 'Arial, sans-serif', previewStyle: 'font-family: Arial, sans-serif' },
    { label: 'Georgia', value: 'Georgia, serif', previewStyle: 'font-family: Georgia, serif' },
    { label: 'Times New Roman', value: "'Times New Roman', serif", previewStyle: "font-family: 'Times New Roman', serif" },
    { label: 'Courier New', value: "'Courier New', monospace", previewStyle: "font-family: 'Courier New', monospace" },
    { label: 'Verdana', value: 'Verdana, sans-serif', previewStyle: 'font-family: Verdana, sans-serif' },
    { label: 'Tahoma', value: 'Tahoma, sans-serif', previewStyle: 'font-family: Tahoma, sans-serif' },
    { label: 'Trebuchet MS', value: "'Trebuchet MS', sans-serif", previewStyle: "font-family: 'Trebuchet MS', sans-serif" },
    { label: 'Lucida Sans', value: "'Lucida Sans Unicode', sans-serif", previewStyle: "font-family: 'Lucida Sans Unicode', sans-serif" }
];

const SIZE_OPTIONS = [
    { label: 'Small', value: '2' },
    { label: 'Normal', value: '3' },
    { label: 'Medium', value: '4' },
    { label: 'Large', value: '5' },
    { label: 'Huge', value: '6' }
];

const HEADING_OPTIONS = [
    { label: 'Paragraph', value: 'p', previewStyle: 'font-size: 13px; font-weight: 400' },
    { label: 'Heading 1', value: 'h1', previewStyle: 'font-size: 20px; font-weight: 700' },
    { label: 'Heading 2', value: 'h2', previewStyle: 'font-size: 17px; font-weight: 700' },
    { label: 'Heading 3', value: 'h3', previewStyle: 'font-size: 15px; font-weight: 700' },
    { label: 'Heading 4', value: 'h4', previewStyle: 'font-size: 13px; font-weight: 700' }
];

const COLOR_PALETTE_HEX = [
    '#000000', '#434343', '#666666', '#999999', '#cccccc', '#ffffff',
    '#991b1b', '#c2410c', '#a16207', '#15803d', '#0369a1', '#6d28d9',
    '#ef4444', '#f97316', '#eab308', '#22c55e', '#3b82f6', '#8b5cf6',
    '#fca5a5', '#fdba74', '#fde047', '#86efac', '#93c5fd', '#c4b5fd'
];

const TABLE_GRID_ROWS = 6;
const TABLE_GRID_COLS = 8;

const EMPTY_INLINE = ['b', 'i', 'u', 'em', 'strong', 'span', 'font', 'strike', 's'];

export default class WeaveRichTextEditor extends LightningElement {
    @api label;
    @api placeholder;
    @api required = false;
    @api disabled = false;

    _value = '';
    _lastEmitted = null;
    _needsSync = true;
    _savedRange = null;
    _pendingNormalize = null;
    _boundCloseDropdowns = null;

    // Dropdown toggles
    @track _showFontDropdown = false;
    @track _showSizeDropdown = false;
    @track _showHeadingDropdown = false;
    @track _showTextColorPanel = false;
    @track _showHighlightColorPanel = false;
    @track _showTableGrid = false;
    @track _showTableControls = false;

    // Current state labels
    @track _currentFontLabel = 'Arial';
    @track _currentSizeLabel = 'Normal';
    @track _currentHeadingLabel = 'Paragraph';
    @track _currentTextColor = '#000000';
    @track _currentHighlightColor = '#ffff00';

    // Table grid hover state
    @track _tableGridHoverRow = 0;
    @track _tableGridHoverCol = 0;

    // Table editing context
    _activeTableEl = null;
    _activeRowEl = null;
    _activeCellEl = null;

    // Image resize state
    _resizeTarget = null;
    _resizeHandles = [];
    _resizeStartX = 0;
    _resizeStartY = 0;
    _resizeStartW = 0;
    _resizeStartH = 0;
    _boundResizeMove = null;
    _boundResizeEnd = null;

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

    get currentFontLabel() { return this._currentFontLabel; }
    get currentSizeLabel() { return this._currentSizeLabel; }
    get currentHeadingLabel() { return this._currentHeadingLabel; }

    get fontOptions() { return FONT_OPTIONS; }
    get sizeOptions() { return SIZE_OPTIONS; }
    get headingOptions() { return HEADING_OPTIONS; }

    get colorPalette() {
        return COLOR_PALETTE_HEX.map(hex => ({
            hex,
            swatchStyle: `background-color: ${hex}; ${hex === '#ffffff' ? 'border-color: #ccc;' : ''}`
        }));
    }

    get textColorIndicatorStyle() {
        return `background-color: ${this._currentTextColor}`;
    }

    get highlightColorIndicatorStyle() {
        return `background-color: ${this._currentHighlightColor}; padding: 1px 3px; border-radius: 2px;`;
    }

    get tableGridCells() {
        const cells = [];
        for (let r = 1; r <= TABLE_GRID_ROWS; r++) {
            for (let c = 1; c <= TABLE_GRID_COLS; c++) {
                cells.push({
                    key: `${r}-${c}`,
                    row: r,
                    col: c,
                    className: 'rte-grid-cell' +
                        (r <= this._tableGridHoverRow && c <= this._tableGridHoverCol ? ' rte-grid-cell_active' : '')
                });
            }
        }
        return cells;
    }

    get tableGridLabel() {
        if (this._tableGridHoverRow && this._tableGridHoverCol) {
            return `${this._tableGridHoverCol} × ${this._tableGridHoverRow}`;
        }
        return 'Select size';
    }

    connectedCallback() {
        this._boundCloseDropdowns = () => this.closeAllDropdowns();
        document.addEventListener('click', this._boundCloseDropdowns);
        this._boundResizeMove = (e) => this._handleResizeMove(e);
        this._boundResizeEnd = (e) => this._handleResizeEnd(e);
    }

    disconnectedCallback() {
        if (this._boundCloseDropdowns) {
            document.removeEventListener('click', this._boundCloseDropdowns);
        }
        this._clearResizeHandles();
    }

    renderedCallback() {
        this.syncFromValue(false);
    }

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

    // ── Public API ──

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

    @api
    setRangeText(text) {
        this.insertTextAtCursor(text);
    }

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

    // ── Toolbar event handlers ──

    preventBlur(event) {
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
            return;
        }
        this.saveSelection();
        this.emitChange();
    }

    // ── Font family ──

    toggleFontDropdown(event) {
        event.stopPropagation();
        const was = this._showFontDropdown;
        this.closeAllDropdowns();
        this._showFontDropdown = !was;
    }

    handleFontSelect(event) {
        const val = event.currentTarget.dataset.value;
        const label = FONT_OPTIONS.find(f => f.value === val)?.label || 'Arial';
        this._currentFontLabel = label;
        this._showFontDropdown = false;
        const el = this.editorEl;
        if (!el) return;
        el.focus();
        this.restoreSelection();
        try { document.execCommand('fontName', false, val); } catch { /* unsupported */ }
        this.saveSelection();
        this.emitChange();
    }

    // ── Font size ──

    toggleSizeDropdown(event) {
        event.stopPropagation();
        const was = this._showSizeDropdown;
        this.closeAllDropdowns();
        this._showSizeDropdown = !was;
    }

    handleSizeSelect(event) {
        const val = event.currentTarget.dataset.value;
        const label = SIZE_OPTIONS.find(s => s.value === val)?.label || 'Normal';
        this._currentSizeLabel = label;
        this._showSizeDropdown = false;
        const el = this.editorEl;
        if (!el) return;
        el.focus();
        this.restoreSelection();
        try { document.execCommand('fontSize', false, val); } catch { /* unsupported */ }
        this.saveSelection();
        this.emitChange();
    }

    // ── Headings ──

    toggleHeadingDropdown(event) {
        event.stopPropagation();
        const was = this._showHeadingDropdown;
        this.closeAllDropdowns();
        this._showHeadingDropdown = !was;
    }

    handleHeadingSelect(event) {
        const val = event.currentTarget.dataset.value;
        const label = HEADING_OPTIONS.find(h => h.value === val)?.label || 'Paragraph';
        this._currentHeadingLabel = label;
        this._showHeadingDropdown = false;
        const el = this.editorEl;
        if (!el) return;
        el.focus();
        this.restoreSelection();
        try { document.execCommand('formatBlock', false, '<' + val + '>'); } catch { /* unsupported */ }
        this.saveSelection();
        this.emitChange();
    }

    // ── Colors ──

    toggleTextColorPanel(event) {
        event.stopPropagation();
        const was = this._showTextColorPanel;
        this.closeAllDropdowns();
        this._showTextColorPanel = !was;
    }

    toggleHighlightColorPanel(event) {
        event.stopPropagation();
        const was = this._showHighlightColorPanel;
        this.closeAllDropdowns();
        this._showHighlightColorPanel = !was;
    }

    handleColorSelect(event) {
        const color = event.currentTarget.dataset.color;
        const cmd = event.currentTarget.dataset.cmd;
        if (cmd === 'foreColor') {
            this._currentTextColor = color;
            this._showTextColorPanel = false;
        } else {
            this._currentHighlightColor = color;
            this._showHighlightColorPanel = false;
        }
        const el = this.editorEl;
        if (!el) return;
        el.focus();
        this.restoreSelection();
        try { document.execCommand(cmd, false, color); } catch { /* unsupported */ }
        this.saveSelection();
        this.emitChange();
    }

    // ── Table grid picker ──

    toggleTableGrid(event) {
        event.stopPropagation();
        const was = this._showTableGrid;
        this.closeAllDropdowns();
        this._showTableGrid = !was;
        this._tableGridHoverRow = 0;
        this._tableGridHoverCol = 0;
    }

    handleTableGridHover(event) {
        this._tableGridHoverRow = parseInt(event.currentTarget.dataset.row, 10);
        this._tableGridHoverCol = parseInt(event.currentTarget.dataset.col, 10);
    }

    handleTableGridSelect() {
        const rows = this._tableGridHoverRow;
        const cols = this._tableGridHoverCol;
        if (!rows || !cols) return;
        this._showTableGrid = false;

        let html = '<table style="width:100%; border-collapse:collapse; border:1px solid #d9dedf; margin:8px 0;">';
        for (let r = 0; r < rows; r++) {
            html += '<tr>';
            for (let c = 0; c < cols; c++) {
                const tag = r === 0 ? 'th' : 'td';
                const bgStyle = r === 0 ? ' background:#f2f4f4; font-weight:600;' : '';
                html += `<${tag} style="border:1px solid #d9dedf; padding:8px 10px; font-size:13px;${bgStyle}">&nbsp;</${tag}>`;
            }
            html += '</tr>';
        }
        html += '</table><p><br></p>';

        this.insertHtmlAtCursor(html);
    }

    // ── Table editing controls ──

    _detectTableContext() {
        const el = this.editorEl;
        if (!el || !this._savedRange) {
            this._showTableControls = false;
            return;
        }
        let node = this._savedRange.commonAncestorContainer;
        if (node.nodeType === Node.TEXT_NODE) node = node.parentElement;

        let td = null;
        let tr = null;
        let table = null;
        while (node && node !== el) {
            if (!td && (node.tagName === 'TD' || node.tagName === 'TH')) td = node;
            if (!tr && node.tagName === 'TR') tr = node;
            if (!table && node.tagName === 'TABLE') table = node;
            node = node.parentElement;
        }

        this._activeCellEl = td;
        this._activeRowEl = tr;
        this._activeTableEl = table;
        this._showTableControls = !!table;
    }

    handleAddRowAbove() {
        if (!this._activeRowEl || !this._activeTableEl) return;
        const newRow = this._createMatchingRow(this._activeRowEl);
        this._activeRowEl.parentElement.insertBefore(newRow, this._activeRowEl);
        this.emitChange();
    }

    handleAddRowBelow() {
        if (!this._activeRowEl || !this._activeTableEl) return;
        const newRow = this._createMatchingRow(this._activeRowEl);
        this._activeRowEl.parentElement.insertBefore(newRow, this._activeRowEl.nextSibling);
        this.emitChange();
    }

    handleAddColLeft() {
        this._insertColumn(false);
    }

    handleAddColRight() {
        this._insertColumn(true);
    }

    handleDeleteRow() {
        if (!this._activeRowEl || !this._activeTableEl) return;
        const tbody = this._activeRowEl.parentElement;
        this._activeRowEl.remove();
        if (!tbody.querySelector('tr')) {
            this._activeTableEl.remove();
            this._showTableControls = false;
        }
        this.emitChange();
    }

    handleDeleteCol() {
        if (!this._activeCellEl || !this._activeTableEl) return;
        const colIdx = Array.from(this._activeCellEl.parentElement.children).indexOf(this._activeCellEl);
        const rows = this._activeTableEl.querySelectorAll('tr');
        rows.forEach(row => {
            const cells = row.children;
            if (cells[colIdx]) cells[colIdx].remove();
        });
        if (!this._activeTableEl.querySelector('td, th')) {
            this._activeTableEl.remove();
            this._showTableControls = false;
        }
        this.emitChange();
    }

    handleDeleteTable() {
        if (!this._activeTableEl) return;
        this._activeTableEl.remove();
        this._showTableControls = false;
        this.emitChange();
    }

    _createMatchingRow(refRow) {
        const newRow = document.createElement('tr');
        const cellCount = refRow.children.length;
        for (let i = 0; i < cellCount; i++) {
            const td = document.createElement('td');
            td.setAttribute('style', 'border:1px solid #d9dedf; padding:8px 10px; font-size:13px;');
            td.textContent = ' ';
            newRow.appendChild(td);
        }
        return newRow;
    }

    _insertColumn(after) {
        if (!this._activeCellEl || !this._activeTableEl) return;
        const colIdx = Array.from(this._activeCellEl.parentElement.children).indexOf(this._activeCellEl);
        const rows = this._activeTableEl.querySelectorAll('tr');
        rows.forEach((row, rowIdx) => {
            const cells = row.children;
            const refCell = cells[colIdx];
            if (!refCell) return;
            const isHeader = rowIdx === 0 && refCell.tagName === 'TH';
            const newCell = document.createElement(isHeader ? 'th' : 'td');
            const bgStyle = isHeader ? ' background:#f2f4f4; font-weight:600;' : '';
            newCell.setAttribute('style', `border:1px solid #d9dedf; padding:8px 10px; font-size:13px;${bgStyle}`);
            newCell.textContent = ' ';
            if (after) {
                row.insertBefore(newCell, refCell.nextSibling);
            } else {
                row.insertBefore(newCell, refCell);
            }
        });
        this.emitChange();
    }

    // ── Image resize ──

    handleEditorClick(event) {
        this._clearResizeHandles();
        if (event.target.tagName === 'IMG') {
            this._showImageResizeHandles(event.target);
        }
        this._detectTableContext();
    }

    _showImageResizeHandles(img) {
        this._resizeTarget = img;
        const wrap = this.template.querySelector('.rte-editor-wrap');
        if (!wrap) return;
        const editorRect = wrap.getBoundingClientRect();
        const imgRect = img.getBoundingClientRect();
        const positions = [
            { cursor: 'nw-resize', top: imgRect.top - editorRect.top - 4, left: imgRect.left - editorRect.left - 4, corner: 'nw' },
            { cursor: 'ne-resize', top: imgRect.top - editorRect.top - 4, left: imgRect.right - editorRect.left - 4, corner: 'ne' },
            { cursor: 'sw-resize', top: imgRect.bottom - editorRect.top - 4, left: imgRect.left - editorRect.left - 4, corner: 'sw' },
            { cursor: 'se-resize', top: imgRect.bottom - editorRect.top - 4, left: imgRect.right - editorRect.left - 4, corner: 'se' }
        ];
        positions.forEach(pos => {
            const handle = document.createElement('div');
            handle.className = 'rte-resize-handle';
            handle.style.cssText = `position:absolute; top:${pos.top}px; left:${pos.left}px; width:8px; height:8px; background:var(--weave-accent, #2a48c4); border:1px solid #fff; cursor:${pos.cursor}; z-index:10;`;
            handle.dataset.corner = pos.corner;
            handle.addEventListener('mousedown', (e) => this._handleResizeStart(e, pos.corner));
            wrap.appendChild(handle);
            this._resizeHandles.push(handle);
        });
    }

    _clearResizeHandles() {
        this._resizeHandles.forEach(h => h.remove());
        this._resizeHandles = [];
        this._resizeTarget = null;
    }

    _handleResizeStart(event, corner) {
        event.preventDefault();
        event.stopPropagation();
        const img = this._resizeTarget;
        if (!img) return;
        this._resizeStartX = event.clientX;
        this._resizeStartY = event.clientY;
        this._resizeStartW = img.offsetWidth;
        this._resizeStartH = img.offsetHeight;
        this._resizeCorner = corner;
        document.addEventListener('mousemove', this._boundResizeMove);
        document.addEventListener('mouseup', this._boundResizeEnd);
    }

    _handleResizeMove(event) {
        const img = this._resizeTarget;
        if (!img) return;
        const dx = event.clientX - this._resizeStartX;
        const aspect = this._resizeStartW / this._resizeStartH;
        let newW = this._resizeStartW;
        const corner = this._resizeCorner;
        if (corner === 'se' || corner === 'ne') {
            newW = Math.max(20, this._resizeStartW + dx);
        } else {
            newW = Math.max(20, this._resizeStartW - dx);
        }
        const newH = Math.round(newW / aspect);
        img.style.width = newW + 'px';
        img.style.height = newH + 'px';
        img.setAttribute('width', newW);
        img.setAttribute('height', newH);
        this._clearResizeHandles();
        this._showImageResizeHandles(img);
    }

    _handleResizeEnd() {
        document.removeEventListener('mousemove', this._boundResizeMove);
        document.removeEventListener('mouseup', this._boundResizeEnd);
        this.emitChange();
    }

    // ── Core editor handlers ──

    handleInput() {
        this.saveSelection();
        this._detectTableContext();
        this.emitChange();
    }

    handleEditorMouseUp() {
        this.saveSelection();
        this._detectTableContext();
    }

    handleBlur() {
        this.saveSelection();
        this._clearResizeHandles();
        if (this._pendingNormalize) {
            const el = this.editorEl;
            if (el) {
                // eslint-disable-next-line @lwc/lwc/no-inner-html
                el.innerHTML = this._pendingNormalize;
                this._value = this._pendingNormalize;
                this._lastEmitted = this._pendingNormalize;
                this.dispatchEvent(new CustomEvent('change', { detail: { value: this._pendingNormalize } }));
            }
            this._pendingNormalize = null;
        }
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
        const normalized = normalizeHtml(html);
        if (normalized !== html) {
            this._pendingNormalize = normalized;
        }
        this._value = html;
        this._lastEmitted = html;
        this.dispatchEvent(new CustomEvent('change', { detail: { value: html } }));
    }

    closeAllDropdowns() {
        this._showFontDropdown = false;
        this._showSizeDropdown = false;
        this._showHeadingDropdown = false;
        this._showTextColorPanel = false;
        this._showHighlightColorPanel = false;
        this._showTableGrid = false;
    }
}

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

function normalizeHtml(html) {
    if (!html) return html || '';
    const doc = new DOMParser().parseFromString('<body>' + html + '</body>', 'text/html');
    const selector = EMPTY_INLINE.join(',');
    let empties = doc.body.querySelectorAll(selector);
    while (empties.length) {
        let removed = 0;
        empties.forEach(el => {
            if (!el.textContent.trim() && !el.querySelector('img,br,hr,table,input')) {
                el.remove();
                removed++;
            }
        });
        if (!removed) break;
        empties = doc.body.querySelectorAll(selector);
    }
    doc.body.querySelectorAll('li').forEach(li => {
        if (!li.parentElement || !['UL', 'OL'].includes(li.parentElement.tagName)) {
            const ul = document.createElement('ul');
            li.parentElement.insertBefore(ul, li);
            ul.appendChild(li);
        }
    });
    // eslint-disable-next-line @lwc/lwc/no-inner-html
    return doc.body.innerHTML;
}
