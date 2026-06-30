import { IInputs, IOutputs } from "./generated/ManifestTypes";

const TIMEENTRY = "esv_timeentry";
const PROJECT = "esv_project";
const PROJECT_SET = "esv_projects";
const DAY_LABELS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const DEFAULT_PROMPT = "Log my Contoso migration work this week: 4 hours Monday, Tuesday, and Wednesday.";
const TEST_PROJECT_NAME = "Contoso - ERP Migration";
const STATUS_DRAFT = 100000000;
// Action id the log-time confirm card ("Save to timesheet") posts to the Power Apps host;
// handled here via Xrm.Copilot.addActionHandler. See widget/beat2-confirm-card.html.
const LOG_TIME_ACTION = "esv.logTime.save";
// The confirm card runs in the Copilot pane (a nested iframe of this app's top window) and
// posts its "Save" action to window.top. We listen for that message here as the reliable
// trigger; the documented Xrm.Copilot.addActionHandler path stays registered alongside it.
const HOST_ACTION_EVENT = "powerapps.copilot.chat.action";

// esv_category option set (mirrors schema/provision.ps1)
interface CategoryDef { name: string; color: string; billable: boolean; }
const CATEGORY: Record<number, CategoryDef> = {
    100000000: { name: "Standard", color: "#107C10", billable: true },
    100000001: { name: "Invest", color: "#0078D4", billable: false },
    100000002: { name: "Internal", color: "#8764B8", billable: false },
    100000003: { name: "Absence", color: "#A0A0A0", billable: false },
};
const DEFAULT_CATEGORY: CategoryDef = { name: "Other", color: "#8a8886", billable: false };
function catDef(c: number | null): CategoryDef {
    return c != null && CATEGORY[c] ? CATEGORY[c] : DEFAULT_CATEGORY;
}
function hexToRgba(hex: string, alpha: number): string {
    const h = hex.replace("#", "");
    const r = parseInt(h.substring(0, 2), 16);
    const g = parseInt(h.substring(2, 4), 16);
    const b = parseInt(h.substring(4, 6), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}
const DAY_TARGET = 8; // capacity target, hours/day (weekdays)

interface ProjectRow {
    id: string;
    name: string;
    path: string; // top-level ancestor (client / bucket); "" if itself top-level
    category: number | null;
    days: number[];
    stagedDays: boolean[]; // cell holds an entry Copilot just staged (pending submit)
}

// A Copilot-staged entry held in memory only (not yet written to Dataverse). Overlaid onto
// the loaded week so it paints as a staged cell; committed to Dataverse on Submit.
interface StagedEntry {
    projectId: string;
    projectName: string;
    category: number | null;
    dayIndex: number; // 0 = Mon ... 6 = Sun
    hours: number;
}

// One entry the log-time confirm card asks to log (the "Save to timesheet" payload).
interface LogTimeEntry {
    day?: string;          // "Mon".."Sun" — resolved to a real date in the grid's current week
    date?: string;         // "YYYY-MM-DD" — optional explicit fallback only
    hours: number;
    projectName?: string;
    projectCode?: string;  // stable esv_code; preferred for resolution
}

function dateOnly(d: Date): Date {
    return new Date(d.getFullYear(), d.getMonth(), d.getDate());
}

function startOfWeek(base: Date, weekOffset: number): Date {
    const d = dateOnly(base);
    const mondayIndex = (d.getDay() + 6) % 7; // Mon = 0 ... Sun = 6
    d.setDate(d.getDate() - mondayIndex + weekOffset * 7);
    return d;
}

function addDays(d: Date, n: number): Date {
    const r = new Date(d);
    r.setDate(r.getDate() + n);
    return r;
}

function fmtDate(d: Date): string {
    const m = String(d.getMonth() + 1).padStart(2, "0");
    const day = String(d.getDate()).padStart(2, "0");
    return `${d.getFullYear()}-${m}-${day}`;
}

function parseDateOnly(s: string): Date {
    // esv_date returns as "YYYY-MM-DD"; parse as local to avoid timezone shifts.
    const [y, m, d] = s.substring(0, 10).split("-").map(Number);
    return new Date(y, m - 1, d);
}

function fmtHours(n: number): string {
    if (!n) return "";
    return Number.isInteger(n) ? String(n) : n.toFixed(2).replace(/0+$/, "").replace(/\.$/, "");
}

// Map a spoken day ("Mon", "Monday", "tue"...) to a Monday-based index (Mon = 0 ... Sun = 6).
// Returns -1 when unrecognized so the caller can fall back to an explicit date.
function dayIndex(day?: string): number {
    if (!day) return -1;
    const key = day.trim().slice(0, 3).toLowerCase();
    const map: Record<string, number> = { mon: 0, tue: 1, wed: 2, thu: 3, fri: 4, sat: 5, sun: 6 };
    return key in map ? map[key] : -1;
}

export class WeeklyTimesheet implements ComponentFramework.StandardControl<IInputs, IOutputs> {
    private context: ComponentFramework.Context<IInputs>;
    private root: HTMLDivElement;
    private gridEl: HTMLDivElement;
    private statusEl: HTMLDivElement;
    private summaryEl: HTMLDivElement;
    private weekLabelEl: HTMLSpanElement;
    private testBtn: HTMLButtonElement;
    private promptInput: HTMLInputElement;
    private weekOffset = 0;
    private loading = false;
    private projectMeta = new Map<string, { name: string; parentId: string | null; category: number | null }>();
    private submitBtn: HTMLButtonElement;
    // Staged entries Copilot has added but the user has not yet submitted. Held in memory
    // only — nothing is written to Dataverse until Submit commits them — so a reload is a
    // clean reset and a replayed host action never accumulates rows.
    private pendingStaged: StagedEntry[] = [];
    private weekKey = "";
    private actionHandlerRegistered = false;
    private logTimeInFlight = false;
    private hostMessageHandler?: (e: MessageEvent) => void;

    public init(
        context: ComponentFramework.Context<IInputs>,
        notifyOutputChanged: () => void,
        state: ComponentFramework.Dictionary,
        container: HTMLDivElement
    ): void {
        this.context = context;
        this.weekOffset = context.parameters.weekOffset?.raw ?? 0;
        this.buildChrome(container);
        this.applyInputs();
        this.registerCopilotActionHandler();
        this.registerHostMessageBridge();
        void this.loadAndRender();
    }

    public updateView(context: ComponentFramework.Context<IInputs>): void {
        this.context = context;
        const inputOffset = context.parameters.weekOffset?.raw;
        if (inputOffset !== null && inputOffset !== undefined && inputOffset !== this.weekOffset) {
            this.weekOffset = inputOffset;
            void this.loadAndRender();
        }
        this.applyInputs();
    }

    public getOutputs(): IOutputs {
        return {};
    }

    public destroy(): void {
        if (this.hostMessageHandler) {
            window.removeEventListener("message", this.hostMessageHandler);
            this.hostMessageHandler = undefined;
        }
    }

    // ---- UI scaffold -------------------------------------------------------
    private buildChrome(container: HTMLDivElement): void {
        this.root = document.createElement("div");
        this.root.className = "wt-root";

        const header = document.createElement("div");
        header.className = "wt-header";

        const titleWrap = document.createElement("div");
        titleWrap.className = "wt-titlewrap";
        const title = document.createElement("div");
        title.className = "wt-title";
        title.textContent = "Weekly timesheet";
        this.summaryEl = document.createElement("div");
        this.summaryEl.className = "wt-summary";
        titleWrap.append(title, this.summaryEl);

        const nav = document.createElement("div");
        nav.className = "wt-nav";
        const prev = this.button("\u2039", "wt-nav-btn", () => this.shiftWeek(-1));
        const next = this.button("\u203a", "wt-nav-btn", () => this.shiftWeek(1));
        const today = this.button("Today", "wt-nav-btn wt-today-btn", () => this.goToday());
        this.weekLabelEl = document.createElement("span");
        this.weekLabelEl.className = "wt-week-label";
        nav.append(prev, this.weekLabelEl, next, today);

        const actions = document.createElement("div");
        actions.className = "wt-actions";
        const copilotBtn = this.button("Open Copilot", "wt-btn wt-btn-ghost", () => void this.openCopilotPane());
        this.testBtn = this.button("Test: create via WebAPI", "wt-btn wt-btn-ghost", () => void this.createTestEntry());
        this.submitBtn = this.button("Submit", "wt-btn wt-btn-commit", () => void this.commitStaged());
        this.submitBtn.style.display = "none";
        const refresh = this.button("Refresh", "wt-btn wt-btn-ghost", () => void this.loadAndRender());
        actions.append(copilotBtn, this.testBtn, this.submitBtn, refresh);

        header.append(titleWrap, nav, actions);

        // Natural-language entry, right inside the hero surface (no need to open the
        // Copilot pane and retype). Sends the typed text through the same agent round-trip.
        const promptBar = document.createElement("div");
        promptBar.className = "wt-promptbar";
        const spark = document.createElement("span");
        spark.className = "wt-spark";
        spark.textContent = "\u2728";
        this.promptInput = document.createElement("input");
        this.promptInput.type = "text";
        this.promptInput.className = "wt-prompt-input";
        this.promptInput.placeholder = "Ask Copilot to log time\u2026";
        this.promptInput.value = this.context.parameters.copilotPrompt?.raw || DEFAULT_PROMPT;
        this.promptInput.addEventListener("keydown", (ev: KeyboardEvent) => {
            if (ev.key === "Enter") {
                ev.preventDefault();
                void this.sendToCopilot();
            }
        });
        const askBtn = this.button("Ask Copilot", "wt-btn wt-btn-primary wt-ask-btn", () => void this.sendToCopilot());
        promptBar.append(spark, this.promptInput, askBtn);

        this.statusEl = document.createElement("div");
        this.statusEl.className = "wt-status";

        this.gridEl = document.createElement("div");
        this.gridEl.className = "wt-grid";

        this.root.append(header, promptBar, this.statusEl, this.gridEl);
        container.appendChild(this.root);
    }

    private button(label: string, cls: string, onClick: () => void): HTMLButtonElement {
        const b = document.createElement("button");
        b.type = "button";
        b.className = cls;
        b.textContent = label;
        b.addEventListener("click", onClick);
        return b;
    }

    private applyInputs(): void {
        // Test button defaults ON when unset (first-rev plumbing harness); hide before stage.
        const show = this.context.parameters.showTestButton?.raw;
        this.testBtn.style.display = show === false ? "none" : "";
    }

    private setStatus(msg: string, kind: "" | "ok" | "err" | "busy" = ""): void {
        this.statusEl.textContent = msg;
        this.statusEl.className = "wt-status" + (kind ? " wt-status-" + kind : "");
    }

    // ---- nav ---------------------------------------------------------------
    private shiftWeek(delta: number): void {
        this.weekOffset += delta;
        void this.loadAndRender();
    }
    private goToday(): void {
        this.weekOffset = 0;
        void this.loadAndRender();
    }

    // ---- data --------------------------------------------------------------
    private async loadAndRender(): Promise<void> {
        if (this.loading) return;
        this.loading = true;
        const weekStart = startOfWeek(new Date(), this.weekOffset);
        const weekEnd = addDays(weekStart, 6);
        this.weekLabelEl.textContent = `${fmtDate(weekStart)}  \u2014  ${fmtDate(weekEnd)}`;
        this.setStatus("Loading time entries\u2026", "busy");
        try {
            const rows = this.applyStagedOverlay(await this.fetchWeek(weekStart, weekEnd));
            this.renderGrid(rows, weekStart);
            const n = this.pendingStaged.length;
            if (n > 0) {
                this.setStatus(
                    `Copilot staged ${n === 1 ? "1 entry" : n + " entries"} \u2014 review, then Submit to confirm.`,
                    "ok"
                );
            } else {
                this.setStatus("");
            }
        } catch (e) {
            this.setStatus("Failed to load: " + this.errText(e), "err");
        } finally {
            this.loading = false;
        }
    }

    private async ensureProjectMeta(): Promise<void> {
        if (this.projectMeta.size > 0) return;
        const q = `?$select=esv_projectid,esv_name,esv_category,_esv_parentproject_value`;
        const res = await this.context.webAPI.retrieveMultipleRecords(PROJECT, q);
        for (const p of res.entities) {
            this.projectMeta.set(p["esv_projectid"] as string, {
                name: p["esv_name"] as string,
                parentId: (p["_esv_parentproject_value"] as string) ?? null,
                category: (p["esv_category"] as number) ?? null,
            });
        }
    }

    // Walk the parent chain to the root; returns the top-level ancestor name ("" if itself top-level).
    private topAncestorName(id: string): string {
        let curId: string | null = id;
        const seen = new Set<string>();
        let rootName = "";
        while (curId && !seen.has(curId)) {
            seen.add(curId);
            const pid: string | null = this.projectMeta.get(curId)?.parentId ?? null;
            if (!pid) break;
            rootName = this.projectMeta.get(pid)?.name ?? rootName;
            curId = pid;
        }
        return rootName;
    }

    private async fetchWeek(weekStart: Date, weekEnd: Date): Promise<ProjectRow[]> {
        await this.ensureProjectMeta();
        // Reset staged-draft tracking whenever the visible week changes.
        const weekKey = fmtDate(weekStart);
        if (weekKey !== this.weekKey) {
            this.weekKey = weekKey;
            this.pendingStaged = [];
        }
        const query =
            `?$select=esv_timeentryid,esv_date,esv_duration,esv_status,_esv_project_value` +
            `&$expand=esv_Project($select=esv_name,esv_category)` +
            `&$filter=esv_date ge ${fmtDate(weekStart)} and esv_date le ${fmtDate(weekEnd)}` +
            `&$orderby=esv_date asc`;
        const res = await this.context.webAPI.retrieveMultipleRecords(TIMEENTRY, query);
        const byProject = new Map<string, ProjectRow>();
        for (const e of res.entities) {
            const projId = e["_esv_project_value"] as string;
            if (!projId) continue;
            const proj = (e["esv_Project"] ?? {}) as Record<string, unknown>;
            const name =
                (proj["esv_name"] as string) ??
                this.projectMeta.get(projId)?.name ??
                (e["_esv_project_value@OData.Community.Display.V1.FormattedValue"] as string) ??
                "(unknown)";
            const category = (proj["esv_category"] as number) ?? this.projectMeta.get(projId)?.category ?? null;
            let row = byProject.get(projId);
            if (!row) {
                row = {
                    id: projId,
                    name,
                    path: this.topAncestorName(projId),
                    category,
                    days: [0, 0, 0, 0, 0, 0, 0],
                    stagedDays: [false, false, false, false, false, false, false],
                };
                byProject.set(projId, row);
            }
            const d = parseDateOnly(e["esv_date"] as string);
            const idx = (d.getDay() + 6) % 7;
            row.days[idx] += Number(e["esv_duration"]) || 0;
        }
        return [...byProject.values()].sort(
            (a, b) => (a.path || a.name).localeCompare(b.path || b.name) || a.name.localeCompare(b.name)
        );
    }

    // ---- render ------------------------------------------------------------
    private renderGrid(rows: ProjectRow[], weekStart: Date): void {
        this.gridEl.textContent = "";
        const today = dateOnly(new Date());
        const yesterday = addDays(today, -1);

        const table = document.createElement("table");
        table.className = "wt-table";

        const thead = document.createElement("thead");
        const htr = document.createElement("tr");
        htr.appendChild(this.th("Project", "wt-col-project"));
        for (let i = 0; i < 7; i++) {
            const d = addDays(weekStart, i);
            const th = document.createElement("th");
            th.className = "wt-col-day";
            if (i >= 5) th.classList.add("wt-weekend");
            if (d.getTime() === today.getTime()) th.classList.add("wt-today");
            if (d.getTime() === yesterday.getTime()) th.classList.add("wt-yesterday");
            const dow = document.createElement("span");
            dow.className = "wt-dow";
            dow.textContent = DAY_LABELS[i];
            const dom = document.createElement("span");
            dom.className = "wt-dom";
            dom.textContent = String(d.getDate());
            th.append(dow, dom);
            htr.appendChild(th);
        }
        htr.appendChild(this.th("Total", "wt-col-total"));
        thead.appendChild(htr);
        table.appendChild(thead);

        const tbody = document.createElement("tbody");
        const colTotals = [0, 0, 0, 0, 0, 0, 0];
        let billable = 0;
        let nonBillable = 0;
        if (rows.length === 0) {
            const tr = document.createElement("tr");
            const td = document.createElement("td");
            td.colSpan = 9;
            td.className = "wt-empty";
            td.textContent = "No time logged this week yet.";
            tr.appendChild(td);
            tbody.appendChild(tr);
        }
        for (const row of rows) {
            const cat = catDef(row.category);
            const tr = document.createElement("tr");

            const nameTd = document.createElement("td");
            nameTd.className = "wt-cell-project";
            nameTd.style.borderLeftColor = cat.color;
            const label = document.createElement("div");
            label.className = "wt-proj-label";
            if (row.path) {
                const pre = document.createElement("span");
                pre.className = "wt-proj-path";
                pre.textContent = `${row.path} \u203a `;
                label.appendChild(pre);
            }
            const leaf = document.createElement("span");
            leaf.className = "wt-proj-leaf";
            leaf.textContent = row.name;
            label.appendChild(leaf);
            const chip = document.createElement("span");
            chip.className = "wt-chip";
            chip.textContent = cat.name;
            chip.style.color = cat.color;
            chip.style.background = hexToRgba(cat.color, 0.12);
            nameTd.append(label, chip);
            tr.appendChild(nameTd);

            let rowTotal = 0;
            for (let i = 0; i < 7; i++) {
                const td = document.createElement("td");
                td.className = "wt-cell-day";
                const d = addDays(weekStart, i);
                if (i >= 5) td.classList.add("wt-weekend");
                if (d.getTime() === today.getTime()) td.classList.add("wt-today");
                if (d.getTime() === yesterday.getTime()) td.classList.add("wt-yesterday");
                const v = row.days[i];
                rowTotal += v;
                colTotals[i] += v;
                if (v) {
                    const pill = document.createElement("span");
                    pill.className = "wt-pill";
                    pill.textContent = fmtHours(v);
                    pill.style.background = hexToRgba(cat.color, 0.14);
                    if (row.stagedDays[i]) {
                        td.classList.add("wt-staged");
                        pill.classList.add("wt-pill-staged");
                        pill.title = "Staged by Copilot \u2014 submit to confirm";
                    }
                    td.appendChild(pill);
                }
                tr.appendChild(td);
            }
            if (cat.billable) billable += rowTotal;
            else nonBillable += rowTotal;

            const totalTd = document.createElement("td");
            totalTd.className = "wt-cell-total";
            totalTd.textContent = fmtHours(rowTotal);
            tr.appendChild(totalTd);
            tbody.appendChild(tr);
        }
        table.appendChild(tbody);

        const tfoot = document.createElement("tfoot");
        const ftr = document.createElement("tr");
        ftr.appendChild(this.tdText("Total", "wt-foot-label"));
        let grand = 0;
        for (let i = 0; i < 7; i++) {
            grand += colTotals[i];
            const td = document.createElement("td");
            td.className = "wt-foot-cell " + this.capacityClass(colTotals[i], i);
            td.textContent = fmtHours(colTotals[i]);
            ftr.appendChild(td);
        }
        ftr.appendChild(this.tdText(fmtHours(grand) || "0", "wt-foot-total"));
        tfoot.appendChild(ftr);
        table.appendChild(tfoot);

        this.gridEl.appendChild(table);
        this.renderSummary(billable, nonBillable);
        this.updateSubmitBtn();
    }

    private updateSubmitBtn(): void {
        if (!this.submitBtn) return;
        const n = this.pendingStaged.length;
        this.submitBtn.style.display = n ? "" : "none";
        this.submitBtn.textContent = n === 1 ? "Submit 1 staged" : `Submit ${n} staged`;
    }

    private capacityClass(hours: number, dayIndex: number): string {
        if (dayIndex >= 5 || hours <= 0) return "";
        if (hours > DAY_TARGET + 0.25) return "wt-cap-over";
        if (hours >= DAY_TARGET - 0.25) return "wt-cap-full";
        return "wt-cap-under";
    }

    private renderSummary(billable: number, nonBillable: number): void {
        if (!this.summaryEl) return;
        this.summaryEl.textContent = "";
        const h = (n: number): string => (fmtHours(n) || "0") + "h";
        const chip = (val: string, label: string, cls: string): HTMLSpanElement => {
            const s = document.createElement("span");
            s.className = "wt-sum " + cls;
            const strong = document.createElement("strong");
            strong.textContent = val;
            s.append(strong, document.createTextNode(" " + label));
            return s;
        };
        this.summaryEl.append(
            chip(h(billable), "billable", "wt-sum-billable"),
            chip(h(billable + nonBillable), "total", "wt-sum-total")
        );
    }

    private th(text: string, cls: string): HTMLTableCellElement {
        const th = document.createElement("th");
        th.className = cls;
        th.textContent = text;
        return th;
    }
    private tdText(text: string, cls: string): HTMLTableCellElement {
        const td = document.createElement("td");
        td.className = cls;
        td.textContent = text;
        return td;
    }

    // ---- Copilot round-trip ------------------------------------------------
    private async sendToCopilot(): Promise<void> {
        const typed = this.promptInput?.value?.trim();
        const prompt = (typed || this.context.parameters.copilotPrompt?.raw || DEFAULT_PROMPT).trim();
        // No PCF-native binding for Copilot; use the model-driven app's global Xrm.Copilot.
        const copilot = (window as unknown as { Xrm?: { Copilot?: CopilotApi } }).Xrm?.Copilot;
        if (!copilot?.sendPromptToM365Copilot) {
            this.setStatus("Xrm.Copilot API isn't available here \u2014 open the control inside the model-driven app.", "err");
            return;
        }
        this.setStatus("Sending prompt to Copilot\u2026", "busy");
        try {
            if (typeof copilot.isM365CopilotEnabled === "function") {
                const r = copilot.isM365CopilotEnabled();
                const enabled = r && typeof (r as Promise<boolean>).then === "function" ? await r : r;
                if (enabled === false) {
                    this.setStatus("M365 Copilot isn't enabled in this environment.", "err");
                    return;
                }
            }
            if (typeof copilot.openM365CopilotPanel === "function") {
                try { await copilot.openM365CopilotPanel(); } catch { /* non-fatal */ }
            }
            const options: { autoSubmit: boolean; gptId?: string } = { autoSubmit: true };
            const agentId = this.context.parameters.agentId?.raw;
            if (agentId) {
                options.gptId = agentId;
            }
            await copilot.sendPromptToM365Copilot(prompt, options);
            this.setStatus("Prompt sent. Watch the Copilot panel \u2014 the matrix refreshes automatically.", "ok");
            this.scheduleRefresh();
        } catch (e) {
            this.setStatus("Copilot call failed: " + this.errText(e), "err");
        }
    }

    // Flow B: just open the Copilot pane so the user can type there manually.
    private async openCopilotPane(): Promise<void> {
        const copilot = (window as unknown as { Xrm?: { Copilot?: CopilotApi } }).Xrm?.Copilot;
        if (typeof copilot?.openM365CopilotPanel !== "function") {
            this.setStatus("Xrm.Copilot API isn't available here \u2014 open the control inside the model-driven app.", "err");
            return;
        }
        try {
            await copilot.openM365CopilotPanel();
            this.setStatus("Copilot panel opened \u2014 type your request there, or use the box above.", "ok");
        } catch (e) {
            this.setStatus("Couldn't open Copilot: " + this.errText(e), "err");
        }
    }

    private scheduleRefresh(): void {
        [4000, 8000, 12000].forEach((ms) => window.setTimeout(() => void this.loadAndRender(), ms));
    }

    // Commit the staged (Copilot-added) entries — the only Dataverse write in the flow. Each
    // staged cell becomes a real Draft row through a mainstream create, so server validation,
    // business rules and security all apply (the same path a person hits). Until this runs
    // nothing is persisted: a reload simply discards the staged state.
    private async commitStaged(): Promise<void> {
        const items = [...this.pendingStaged];
        if (items.length === 0) {
            this.setStatus("Nothing staged to submit.", "");
            return;
        }
        this.setStatus(`Submitting ${items.length === 1 ? "1 entry" : items.length + " entries"}\u2026`, "busy");
        try {
            const weekStart = startOfWeek(new Date(), this.weekOffset);
            for (const s of items) {
                await this.context.webAPI.createRecord(TIMEENTRY, {
                    esv_name: s.projectName || "Time entry",
                    esv_date: fmtDate(addDays(weekStart, s.dayIndex)),
                    esv_duration: s.hours,
                    esv_status: STATUS_DRAFT,
                    "esv_Project@odata.bind": `/${PROJECT_SET}(${s.projectId})`,
                });
            }
            this.pendingStaged = [];
            this.setStatus(`Submitted ${items.length === 1 ? "1 entry" : items.length + " entries"}.`, "ok");
            await this.loadAndRender();
        } catch (e) {
            this.setStatus("Submit failed: " + this.errText(e), "err");
        }
    }

    // ---- log-time confirm card: "Save to timesheet" round-trip -----------------
    // The confirm card in the in-app M365 Copilot panel posts a Power Apps host action
    // (powerapps.copilot.chat.action / esv.logTime.save). We register a handler for it here;
    // it stages the confirmed entries in memory and re-renders so they paint as pending cells
    // (nothing is written to Dataverse until Submit).
    private registerCopilotActionHandler(): void {
        if (this.actionHandlerRegistered) return;
        const copilot = (window as unknown as { Xrm?: { Copilot?: CopilotApi } }).Xrm?.Copilot;
        if (typeof copilot?.addActionHandler !== "function") return;
        const handler = (data: unknown): Promise<void> => {
            const entries = (data as { entries?: LogTimeEntry[] } | undefined)?.entries ?? [];
            return this.stageEntries(entries);
        };
        try {
            const p = copilot.addActionHandler(LOG_TIME_ACTION, handler);
            if (p && typeof (p as Promise<void>).then === "function") {
                void (p as Promise<void>).catch(() => undefined);
            }
            this.actionHandlerRegistered = true;
        } catch { /* non-fatal: handler just won't be wired */ }
    }

    // The confirm card lives in the Copilot pane, a nested iframe of this app's top window.
    // It posts its "Save" action up to window.top, where this listener catches it and STAGES
    // the entries in memory (nothing is written to Dataverse until Submit). This is the reliable
    // trigger (standard cross-frame postMessage, both ends ours); addActionHandler above stays as
    // the documented path. stageEntries dedupes per (project, day), so a duplicate delivery or a
    // reload replay never double-stages.
    private registerHostMessageBridge(): void {
        if (this.hostMessageHandler) return;
        this.hostMessageHandler = (e: MessageEvent): void => {
            const data = e.data as
                | { eventName?: string; action?: string; actionData?: { entries?: LogTimeEntry[] } }
                | undefined;
            if (!data || data.eventName !== HOST_ACTION_EVENT || data.action !== LOG_TIME_ACTION) return;
            const entries = data.actionData?.entries ?? [];
            void this.stageEntries(entries);
        };
        window.addEventListener("message", this.hostMessageHandler);
    }

    // Resolve an entry's Monday-based day index from the spoken day, relative to the week the
    // grid is currently showing — so staged time always lands in the visible week regardless of
    // when or where the demo runs. Falls back to an explicit date, then today.
    private resolveDayIndex(entry: LogTimeEntry): number {
        const di = dayIndex(entry.day);
        if (di >= 0) return di;
        if (entry.date && /^\d{4}-\d{2}-\d{2}/.test(String(entry.date))) {
            return (parseDateOnly(String(entry.date)).getDay() + 6) % 7;
        }
        return (new Date().getDay() + 6) % 7;
    }

    // Stage the N Copilot-confirmed entries in memory only — no Dataverse write. They overlay
    // onto the visible week and paint as staged cells; "Submit" commits them later. Staging is
    // idempotent: one staged cell per project/day, so a duplicate or replayed Save never
    // accumulates (the cause of the old "+4h on every reload" behaviour).
    private async stageEntries(entries: LogTimeEntry[]): Promise<void> {
        if (!Array.isArray(entries) || entries.length === 0) return;
        if (this.logTimeInFlight) return;
        this.logTimeInFlight = true;
        this.setStatus(`Staging ${entries.length === 1 ? "1 entry" : entries.length + " entries"}\u2026`, "busy");
        try {
            let staged = 0;
            for (const entry of entries) {
                const projectId = await this.resolveProjectId(entry);
                if (!projectId) continue;
                const idx = this.resolveDayIndex(entry);
                const hours = Number(entry.hours);
                const meta = this.projectMeta.get(projectId);
                const existing = this.pendingStaged.find((s) => s.projectId === projectId && s.dayIndex === idx);
                if (existing) {
                    existing.hours = Number.isFinite(hours) ? hours : existing.hours;
                } else {
                    this.pendingStaged.push({
                        projectId,
                        projectName: entry.projectName || meta?.name || "Time entry",
                        category: meta?.category ?? null,
                        dayIndex: idx,
                        hours: Number.isFinite(hours) ? hours : 0,
                    });
                    staged++;
                }
            }
            this.setStatus(
                this.pendingStaged.length === 0
                    ? "Couldn't match the project \u2014 nothing staged."
                    : `Staged ${staged === 1 ? "1 entry" : staged + " entries"}. Review, then Submit.`,
                this.pendingStaged.length === 0 ? "err" : "ok",
            );
            await this.loadAndRender();
        } catch (e) {
            this.setStatus("Staging failed: " + this.errText(e), "err");
        } finally {
            this.logTimeInFlight = false;
        }
    }

    // Overlay the in-memory staged entries onto the loaded week so they paint as staged cells,
    // with daily and weekly totals updating live. Display only — no persistence.
    private applyStagedOverlay(rows: ProjectRow[]): ProjectRow[] {
        if (this.pendingStaged.length === 0) return rows;
        const byId = new Map(rows.map((r) => [r.id, r]));
        for (const s of this.pendingStaged) {
            let row = byId.get(s.projectId);
            if (!row) {
                const meta = this.projectMeta.get(s.projectId);
                row = {
                    id: s.projectId,
                    name: s.projectName || meta?.name || "(project)",
                    path: this.topAncestorName(s.projectId),
                    category: s.category ?? meta?.category ?? null,
                    days: [0, 0, 0, 0, 0, 0, 0],
                    stagedDays: [false, false, false, false, false, false, false],
                };
                byId.set(s.projectId, row);
                rows.push(row);
            }
            row.days[s.dayIndex] += s.hours;
            row.stagedDays[s.dayIndex] = true;
        }
        return rows.sort(
            (a, b) => (a.path || a.name).localeCompare(b.path || b.name) || a.name.localeCompare(b.name)
        );
    }

    // Resolve a project by stable code first (esv_code), then exact name, then a contains match.
    private async resolveProjectId(entry: LogTimeEntry): Promise<string | null> {
        const byCode = entry.projectCode ? String(entry.projectCode).replace(/'/g, "''") : "";
        const byName = entry.projectName ? String(entry.projectName).replace(/'/g, "''") : "";
        const queries: string[] = [];
        if (byCode) queries.push(`?$select=esv_projectid&$filter=esv_code eq '${byCode}'&$top=1`);
        if (byName) queries.push(`?$select=esv_projectid&$filter=esv_name eq '${byName}'&$top=1`);
        if (byName) queries.push(`?$select=esv_projectid&$filter=contains(esv_name,'${byName}')&$top=1`);
        for (const q of queries) {
            try {
                const r = await this.context.webAPI.retrieveMultipleRecords(PROJECT, q);
                if (r.entities.length > 0) return r.entities[0]["esv_projectid"] as string;
            } catch { /* try the next resolution strategy */ }
        }
        return null;
    }

    // ---- deterministic plumbing test (WebAPI create) -----------------------
    private async createTestEntry(): Promise<void> {
        this.setStatus("Creating a test entry via WebAPI\u2026", "busy");
        try {
            const filter = TEST_PROJECT_NAME.replace(/'/g, "''");
            const projQuery = `?$select=esv_projectid,esv_name&$filter=esv_name eq '${filter}'`;
            const projects = await this.context.webAPI.retrieveMultipleRecords(PROJECT, projQuery);
            if (projects.entities.length === 0) {
                this.setStatus(`Project '${TEST_PROJECT_NAME}' not found \u2014 seed data first.`, "err");
                return;
            }
            const projectId = projects.entities[0]["esv_projectid"] as string;
            const yesterday = addDays(dateOnly(new Date()), -1);
            await this.context.webAPI.createRecord(TIMEENTRY, {
                esv_name: "ERP migration work",
                esv_date: fmtDate(yesterday),
                esv_duration: 4,
                "esv_Project@odata.bind": `/${PROJECT_SET}(${projectId})`,
            });
            this.setStatus("Test entry created (4 h, yesterday). Refreshing\u2026", "ok");
            await this.loadAndRender();
        } catch (e) {
            this.setStatus("Test create failed: " + this.errText(e), "err");
        }
    }

    private errText(e: unknown): string {
        if (e && typeof e === "object" && "message" in e) return String((e as { message: unknown }).message);
        return String(e);
    }
}

interface CopilotApi {
    sendPromptToM365Copilot(promptText: string, options?: { autoSubmit?: boolean; gptId?: string }): Promise<void>;
    isM365CopilotEnabled?(): boolean | Promise<boolean>;
    openM365CopilotPanel?(): Promise<void> | void;
    addActionHandler?(actionId: string, handler: (data: unknown) => void | Promise<void>): Promise<void> | void;
}
