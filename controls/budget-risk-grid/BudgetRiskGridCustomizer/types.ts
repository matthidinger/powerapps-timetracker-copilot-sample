import * as React from "react";

/** Provides APIs to customize Power Apps OneGrid */
export interface PAOneGridCustomizer {
  /** Provides overrides for built-in cell renderers */
  cellRendererOverrides?: CellRendererOverrides;
  /** Provides overrides for built-in cell editors */
  cellEditorOverrides?: CellEditorOverrides;
}

/** Provide cell renderer overrides per column data type. */
// eslint-disable-next-line @typescript-eslint/consistent-indexed-object-style
export type CellRendererOverrides = {
  [dataType in ColumnDataType]?: (
    props: CellRendererProps,
    rendererParams: GetRendererParams
  ) => React.ReactElement | null | undefined;
};

/** Provide cell editor overrides per column data type. */
// eslint-disable-next-line @typescript-eslint/consistent-indexed-object-style
export type CellEditorOverrides = {
  [dataType in ColumnDataType]?: (
    defaultProps: CellEditorProps,
    rendererParams: GetEditorParams
  ) => React.ReactElement | null | undefined;
};

export interface CellRendererProps {
  /** Raw value of the cell */
  readonly value: unknown;
  /** True when grid is in RTL mode */
  readonly isRTLMode?: boolean;
  /** Cell column data type */
  readonly columnDataType?: ColumnDataType;
  /** Formatted value of the cell */
  readonly formattedValue?: string;
  /** HTML element containing the cell */
  readonly cellContainerElement?: HTMLElement;
  /** True when the cell column is editable */
  readonly columnEditable?: boolean;
}

export interface GetRendererParams {
  /** Column definitions for all visible columns in the grid */
  readonly colDefs: ColumnDefinition[];
  /** Cell column index */
  readonly columnIndex: number;
  /** Cell row data */
  readonly rowData?: RowData;
}

export interface CellEditorProps {
  readonly value: unknown;
  readonly columnDataType?: ColumnDataType;
  readonly onChange: (newValue: unknown) => void;
}

export interface GetEditorParams {
  readonly colDefs: ColumnDefinition[];
  readonly columnIndex: number;
  readonly rowData?: RowData;
}

export const RECID = "__rec_id";
export interface RowData {
  readonly [RECID]: string;
}

export interface ColumnDefinition {
  /** Field name (logical name of the column) */
  readonly name: string;
  readonly displayName?: string;
  readonly colId?: string;
  readonly dataType: string;
  readonly isPrimary: boolean;
}

export type ColumnDataType =
  | "Text"
  | "Email"
  | "Phone"
  | "Ticker"
  | "URL"
  | "TextArea"
  | "Lookup"
  | "Customer"
  | "Owner"
  | "MultiSelectPicklist"
  | "OptionSet"
  | "TwoOptions"
  | "Duration"
  | "Language"
  | "Multiple"
  | "TimeZone"
  | "Integer"
  | "Currency"
  | "Decimal"
  | "FloatingPoint"
  | "AutoNumber"
  | "DateOnly"
  | "DateAndTime"
  | "Image"
  | "File"
  | "Persona";
