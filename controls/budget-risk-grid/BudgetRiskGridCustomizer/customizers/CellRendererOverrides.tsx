import * as React from "react";
import { CellRendererProps, CellRendererOverrides, GetRendererParams } from "../types";

/**
 * esv_status (project Status) choice → color, pulled live from the table's option metadata.
 * Value/color are the source of truth on the table; keep in sync if the choice changes.
 */
const STATUS_COLORS: Record<number, string> = {
  100000000: "#A0A0A0", // Not Started
  100000001: "#107C10", // On Track
  100000002: "#F7630C", // At Risk
  100000003: "#D13438", // Over Budget
  100000004: "#8764B8", // On Hold
  100000005: "#0078D4", // Completed
};

const STATUS_COLUMN = "esv_status";
const FALLBACK_COLOR = "#605E5C";

/**
 * Budget-risk numeric columns (logical names confirmed live against the esv_project schema).
 * esv_percentconsumed is stored as a whole percent (e.g. 108.00 = 108%); esv_remaininghours goes
 * negative when a project is over budget.
 */
const PERCENT_COLUMN = "esv_percentconsumed";
const REMAINING_COLUMN = "esv_remaininghours";
const LOGGED_COLUMN = "esv_loggedhours";
const BUDGETED_COLUMN = "esv_budgetedhours";

const GREEN = "#107C10";
const ORANGE = "#F7630C";
const RED = "#D13438";
const NEUTRAL = "#323130";
const MUTED = "#605E5C";

function hexToRgba(hex: string, alpha: number): string {
  const h = hex.replace("#", "");
  const r = parseInt(h.substring(0, 2), 16);
  const g = parseInt(h.substring(2, 4), 16);
  const b = parseInt(h.substring(4, 6), 16);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

function toNumber(raw: unknown): number {
  if (typeof raw === "number") return raw;
  if (typeof raw === "string") {
    const n = parseFloat(raw.replace(/[^0-9.-]/g, ""));
    return Number.isFinite(n) ? n : NaN;
  }
  return NaN;
}

/**
 * Best-effort read of a sibling column value from the row record. The documented contract only
 * guarantees the record id, so this is defensive: if the value isn't present we return undefined
 * and the caller falls back to a neutral (non-judgmental) treatment rather than guessing.
 */
function readSibling(params: GetRendererParams, logicalName: string): number | undefined {
  const row = params.rowData as unknown as Record<string, unknown> | undefined;
  if (!row) return undefined;
  const n = toNumber(row[logicalName]);
  return Number.isFinite(n) ? n : undefined;
}

function percentColor(pct: number): string {
  if (pct > 100) return RED;
  if (pct >= 85) return ORANGE;
  return GREEN;
}

const tabularNumber: React.CSSProperties = {
  fontVariantNumeric: "tabular-nums",
  fontSize: 12,
};

function renderStatusPill(props: CellRendererProps, params: GetRendererParams): React.ReactElement {
  const value = props.value as number;
  const color = STATUS_COLORS[value] ?? FALLBACK_COLOR;
  const label = props.formattedValue ?? "";

  return (
    <span
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: 6,
        maxWidth: "100%",
        padding: "2px 10px",
        borderRadius: 999,
        backgroundColor: hexToRgba(color, 0.14),
        border: `1px solid ${hexToRgba(color, 0.32)}`,
        color: color,
        fontWeight: 600,
        fontSize: 12,
        lineHeight: "18px",
        whiteSpace: "nowrap",
        overflow: "hidden",
        textOverflow: "ellipsis",
      }}
      title={label}
    >
      <span
        style={{
          flex: "0 0 auto",
          width: 7,
          height: 7,
          borderRadius: "50%",
          backgroundColor: color,
        }}
      />
      {label}
    </span>
  );
}

function renderProgressBar(value: number): React.ReactElement {
  const color = percentColor(value);
  const fill = Math.max(0, Math.min(value, 100));
  return (
    <div
      style={{ display: "flex", alignItems: "center", gap: 8, width: "100%", minWidth: 90 }}
      title={`${Math.round(value)}% consumed`}
    >
      <div
        style={{
          position: "relative",
          flex: "1 1 auto",
          height: 8,
          minWidth: 36,
          borderRadius: 999,
          backgroundColor: hexToRgba(color, 0.16),
          overflow: "hidden",
        }}
      >
        <div
          style={{
            position: "absolute",
            insetInlineStart: 0,
            top: 0,
            bottom: 0,
            width: `${fill}%`,
            backgroundColor: color,
            borderRadius: 999,
          }}
        />
      </div>
      <span
        style={{
          ...tabularNumber,
          flex: "0 0 auto",
          fontWeight: 600,
          color,
          minWidth: 36,
          textAlign: "right",
        }}
      >
        {Math.round(value)}%
      </span>
    </div>
  );
}

function renderColoredNumber(text: string, color: string, weight: number): React.ReactElement {
  return (
    <span
      style={{
        ...tabularNumber,
        display: "block",
        width: "100%",
        textAlign: "right",
        fontWeight: weight,
        color,
      }}
    >
      {text}
    </span>
  );
}

function renderRemaining(value: number, formatted: string): React.ReactElement {
  const color = value < 0 ? RED : value === 0 ? ORANGE : GREEN;
  const text = formatted || String(value);
  return (
    <span
      style={{
        ...tabularNumber,
        display: "inline-flex",
        alignItems: "center",
        gap: 4,
        float: "right",
        padding: "1px 8px",
        borderRadius: 6,
        fontWeight: 600,
        color,
        backgroundColor: hexToRgba(color, 0.12),
      }}
      title={value < 0 ? "Over budget" : "Hours remaining"}
    >
      {text}
    </span>
  );
}

function renderNumeric(
  props: CellRendererProps,
  params: GetRendererParams
): React.ReactElement | undefined {
  const colName = params.colDefs[params.columnIndex]?.name;
  if (
    colName !== PERCENT_COLUMN &&
    colName !== REMAINING_COLUMN &&
    colName !== LOGGED_COLUMN &&
    colName !== BUDGETED_COLUMN
  ) {
    return undefined;
  }

  const num = toNumber(props.value);
  const formatted = props.formattedValue ?? (Number.isFinite(num) ? String(num) : "");

  switch (colName) {
    case PERCENT_COLUMN:
      return Number.isFinite(num) ? renderProgressBar(num) : undefined;

    case REMAINING_COLUMN:
      return Number.isFinite(num) ? renderRemaining(num, formatted) : undefined;

    case LOGGED_COLUMN: {
      // Self-contained value; flag red only when we can confirm it exceeds the budgeted hours.
      const budget = readSibling(params, BUDGETED_COLUMN);
      const over = budget !== undefined && Number.isFinite(num) && num > budget;
      return renderColoredNumber(formatted, over ? RED : NEUTRAL, over ? 700 : 600);
    }

    case BUDGETED_COLUMN:
      // The budget is the reference line, not a risk signal: render it muted, no color judgment.
      return renderColoredNumber(formatted, MUTED, 500);

    default:
      return undefined;
  }
}

export const cellRendererOverrides: CellRendererOverrides = {
  ["OptionSet"]: (props: CellRendererProps, params: GetRendererParams) => {
    // Only take over the Status column; every other choice column keeps default rendering.
    const colName = params.colDefs[params.columnIndex]?.name;
    if (colName !== STATUS_COLUMN) {
      return undefined;
    }
    return renderStatusPill(props, params);
  },
  // Register across numeric data-type buckets so the override fires whichever bucket the grid
  // assigns these Decimal columns to; renderNumeric narrows to the four budget-risk columns.
  ["Decimal"]: renderNumeric,
  ["FloatingPoint"]: renderNumeric,
  ["Currency"]: renderNumeric,
  ["Integer"]: renderNumeric,
};
