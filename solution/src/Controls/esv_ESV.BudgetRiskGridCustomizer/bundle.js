/*
 * ATTENTION: The "eval" devtool has been used (maybe by default in mode: "development").
 * This devtool is neither made for production nor for readable output files.
 * It uses "eval()" calls to create a separate source file in the browser devtools.
 * If you are trying to read the output file, select a different devtool (https://webpack.js.org/configuration/devtool/)
 * or disable the default devtool with "devtool: false".
 * If you are looking for production-ready output files, see mode: "production" (https://webpack.js.org/configuration/mode/).
 */
var pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad;
/******/ (() => { // webpackBootstrap
/******/ 	"use strict";
/******/ 	var __webpack_modules__ = ({

/***/ "./BudgetRiskGridCustomizer/customizers/CellRendererOverrides.tsx"
/*!************************************************************************!*\
  !*** ./BudgetRiskGridCustomizer/customizers/CellRendererOverrides.tsx ***!
  \************************************************************************/
(__unused_webpack_module, __webpack_exports__, __webpack_require__) {

eval("{__webpack_require__.r(__webpack_exports__);\n/* harmony export */ __webpack_require__.d(__webpack_exports__, {\n/* harmony export */   cellRendererOverrides: () => (/* binding */ cellRendererOverrides)\n/* harmony export */ });\n/* harmony import */ var react__WEBPACK_IMPORTED_MODULE_0__ = __webpack_require__(/*! react */ \"react\");\n/* harmony import */ var react__WEBPACK_IMPORTED_MODULE_0___default = /*#__PURE__*/__webpack_require__.n(react__WEBPACK_IMPORTED_MODULE_0__);\n\n/**\n * esv_status (project Status) choice → color, pulled live from eppc2026 option metadata.\n * Value/color are the source of truth on the table; keep in sync if the choice changes.\n */\nvar STATUS_COLORS = {\n  100000000: \"#A0A0A0\",\n  // Not Started\n  100000001: \"#107C10\",\n  // On Track\n  100000002: \"#F7630C\",\n  // At Risk\n  100000003: \"#D13438\",\n  // Over Budget\n  100000004: \"#8764B8\",\n  // On Hold\n  100000005: \"#0078D4\" // Completed\n};\nvar STATUS_COLUMN = \"esv_status\";\nvar FALLBACK_COLOR = \"#605E5C\";\n/**\n * Budget-risk numeric columns (logical names confirmed live against eppc2026 esv_project schema).\n * esv_percentconsumed is stored as a whole percent (e.g. 108.00 = 108%); esv_remaininghours goes\n * negative when a project is over budget.\n */\nvar PERCENT_COLUMN = \"esv_percentconsumed\";\nvar REMAINING_COLUMN = \"esv_remaininghours\";\nvar LOGGED_COLUMN = \"esv_loggedhours\";\nvar BUDGETED_COLUMN = \"esv_budgetedhours\";\nvar GREEN = \"#107C10\";\nvar ORANGE = \"#F7630C\";\nvar RED = \"#D13438\";\nvar NEUTRAL = \"#323130\";\nvar MUTED = \"#605E5C\";\nfunction hexToRgba(hex, alpha) {\n  var h = hex.replace(\"#\", \"\");\n  var r = parseInt(h.substring(0, 2), 16);\n  var g = parseInt(h.substring(2, 4), 16);\n  var b = parseInt(h.substring(4, 6), 16);\n  return \"rgba(\".concat(r, \", \").concat(g, \", \").concat(b, \", \").concat(alpha, \")\");\n}\nfunction toNumber(raw) {\n  if (typeof raw === \"number\") return raw;\n  if (typeof raw === \"string\") {\n    var n = parseFloat(raw.replace(/[^0-9.-]/g, \"\"));\n    return Number.isFinite(n) ? n : NaN;\n  }\n  return NaN;\n}\n/**\n * Best-effort read of a sibling column value from the row record. The documented contract only\n * guarantees the record id, so this is defensive: if the value isn't present we return undefined\n * and the caller falls back to a neutral (non-judgmental) treatment rather than guessing.\n */\nfunction readSibling(params, logicalName) {\n  var row = params.rowData;\n  if (!row) return undefined;\n  var n = toNumber(row[logicalName]);\n  return Number.isFinite(n) ? n : undefined;\n}\nfunction percentColor(pct) {\n  if (pct > 100) return RED;\n  if (pct >= 85) return ORANGE;\n  return GREEN;\n}\nvar tabularNumber = {\n  fontVariantNumeric: \"tabular-nums\",\n  fontSize: 12\n};\nfunction renderStatusPill(props, params) {\n  var _a, _b;\n  var value = props.value;\n  var color = (_a = STATUS_COLORS[value]) !== null && _a !== void 0 ? _a : FALLBACK_COLOR;\n  var label = (_b = props.formattedValue) !== null && _b !== void 0 ? _b : \"\";\n  return /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"span\", {\n    style: {\n      display: \"inline-flex\",\n      alignItems: \"center\",\n      gap: 6,\n      maxWidth: \"100%\",\n      padding: \"2px 10px\",\n      borderRadius: 999,\n      backgroundColor: hexToRgba(color, 0.14),\n      border: \"1px solid \".concat(hexToRgba(color, 0.32)),\n      color: color,\n      fontWeight: 600,\n      fontSize: 12,\n      lineHeight: \"18px\",\n      whiteSpace: \"nowrap\",\n      overflow: \"hidden\",\n      textOverflow: \"ellipsis\"\n    },\n    title: label\n  }, /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"span\", {\n    style: {\n      flex: \"0 0 auto\",\n      width: 7,\n      height: 7,\n      borderRadius: \"50%\",\n      backgroundColor: color\n    }\n  }), label);\n}\nfunction renderProgressBar(value) {\n  var color = percentColor(value);\n  var fill = Math.max(0, Math.min(value, 100));\n  return /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"div\", {\n    style: {\n      display: \"flex\",\n      alignItems: \"center\",\n      gap: 8,\n      width: \"100%\",\n      minWidth: 90\n    },\n    title: \"\".concat(Math.round(value), \"% consumed\")\n  }, /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"div\", {\n    style: {\n      position: \"relative\",\n      flex: \"1 1 auto\",\n      height: 8,\n      minWidth: 36,\n      borderRadius: 999,\n      backgroundColor: hexToRgba(color, 0.16),\n      overflow: \"hidden\"\n    }\n  }, /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"div\", {\n    style: {\n      position: \"absolute\",\n      insetInlineStart: 0,\n      top: 0,\n      bottom: 0,\n      width: \"\".concat(fill, \"%\"),\n      backgroundColor: color,\n      borderRadius: 999\n    }\n  })), /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"span\", {\n    style: Object.assign(Object.assign({}, tabularNumber), {\n      flex: \"0 0 auto\",\n      fontWeight: 600,\n      color,\n      minWidth: 36,\n      textAlign: \"right\"\n    })\n  }, Math.round(value), \"%\"));\n}\nfunction renderColoredNumber(text, color, weight) {\n  return /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"span\", {\n    style: Object.assign(Object.assign({}, tabularNumber), {\n      display: \"block\",\n      width: \"100%\",\n      textAlign: \"right\",\n      fontWeight: weight,\n      color\n    })\n  }, text);\n}\nfunction renderRemaining(value, formatted) {\n  var color = value < 0 ? RED : value === 0 ? ORANGE : GREEN;\n  var text = formatted || String(value);\n  return /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_0__.createElement(\"span\", {\n    style: Object.assign(Object.assign({}, tabularNumber), {\n      display: \"inline-flex\",\n      alignItems: \"center\",\n      gap: 4,\n      float: \"right\",\n      padding: \"1px 8px\",\n      borderRadius: 6,\n      fontWeight: 600,\n      color,\n      backgroundColor: hexToRgba(color, 0.12)\n    }),\n    title: value < 0 ? \"Over budget\" : \"Hours remaining\"\n  }, text);\n}\nfunction renderNumeric(props, params) {\n  var _a, _b;\n  var colName = (_a = params.colDefs[params.columnIndex]) === null || _a === void 0 ? void 0 : _a.name;\n  if (colName !== PERCENT_COLUMN && colName !== REMAINING_COLUMN && colName !== LOGGED_COLUMN && colName !== BUDGETED_COLUMN) {\n    return undefined;\n  }\n  var num = toNumber(props.value);\n  var formatted = (_b = props.formattedValue) !== null && _b !== void 0 ? _b : Number.isFinite(num) ? String(num) : \"\";\n  switch (colName) {\n    case PERCENT_COLUMN:\n      return Number.isFinite(num) ? renderProgressBar(num) : undefined;\n    case REMAINING_COLUMN:\n      return Number.isFinite(num) ? renderRemaining(num, formatted) : undefined;\n    case LOGGED_COLUMN:\n      {\n        // Self-contained value; flag red only when we can confirm it exceeds the budgeted hours.\n        var budget = readSibling(params, BUDGETED_COLUMN);\n        var over = budget !== undefined && Number.isFinite(num) && num > budget;\n        return renderColoredNumber(formatted, over ? RED : NEUTRAL, over ? 700 : 600);\n      }\n    case BUDGETED_COLUMN:\n      // The budget is the reference line, not a risk signal: render it muted, no color judgment.\n      return renderColoredNumber(formatted, MUTED, 500);\n    default:\n      return undefined;\n  }\n}\nvar cellRendererOverrides = {\n  [\"OptionSet\"]: (props, params) => {\n    var _a;\n    // Only take over the Status column; every other choice column keeps default rendering.\n    var colName = (_a = params.colDefs[params.columnIndex]) === null || _a === void 0 ? void 0 : _a.name;\n    if (colName !== STATUS_COLUMN) {\n      return undefined;\n    }\n    return renderStatusPill(props, params);\n  },\n  // Register across numeric data-type buckets so the override fires whichever bucket the grid\n  // assigns these Decimal columns to; renderNumeric narrows to the four budget-risk columns.\n  [\"Decimal\"]: renderNumeric,\n  [\"FloatingPoint\"]: renderNumeric,\n  [\"Currency\"]: renderNumeric,\n  [\"Integer\"]: renderNumeric\n};\n\n//# sourceURL=webpack://pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad/./BudgetRiskGridCustomizer/customizers/CellRendererOverrides.tsx?\n}");

/***/ },

/***/ "./BudgetRiskGridCustomizer/index.ts"
/*!*******************************************!*\
  !*** ./BudgetRiskGridCustomizer/index.ts ***!
  \*******************************************/
(__unused_webpack_module, __webpack_exports__, __webpack_require__) {

eval("{__webpack_require__.r(__webpack_exports__);\n/* harmony export */ __webpack_require__.d(__webpack_exports__, {\n/* harmony export */   BudgetRiskGridCustomizer: () => (/* binding */ BudgetRiskGridCustomizer)\n/* harmony export */ });\n/* harmony import */ var _customizers_CellRendererOverrides__WEBPACK_IMPORTED_MODULE_0__ = __webpack_require__(/*! ./customizers/CellRendererOverrides */ \"./BudgetRiskGridCustomizer/customizers/CellRendererOverrides.tsx\");\n/* harmony import */ var react__WEBPACK_IMPORTED_MODULE_1__ = __webpack_require__(/*! react */ \"react\");\n/* harmony import */ var react__WEBPACK_IMPORTED_MODULE_1___default = /*#__PURE__*/__webpack_require__.n(react__WEBPACK_IMPORTED_MODULE_1__);\n\n\nclass BudgetRiskGridCustomizer {\n  constructor() {\n    // Empty\n  }\n  init(context, notifyOutputChanged, state) {\n    var eventName = context.parameters.EventName.raw;\n    if (eventName) {\n      var customizer = {\n        cellRendererOverrides: _customizers_CellRendererOverrides__WEBPACK_IMPORTED_MODULE_0__.cellRendererOverrides\n      };\n      // eslint-disable-next-line @typescript-eslint/no-explicit-any\n      context.factory.fireEvent(eventName, customizer);\n    }\n  }\n  updateView(context) {\n    return /*#__PURE__*/react__WEBPACK_IMPORTED_MODULE_1__.createElement(react__WEBPACK_IMPORTED_MODULE_1__.Fragment);\n  }\n  getOutputs() {\n    return {};\n  }\n  destroy() {\n    // Add code to cleanup control if necessary\n  }\n}\n\n//# sourceURL=webpack://pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad/./BudgetRiskGridCustomizer/index.ts?\n}");

/***/ },

/***/ "react"
/*!***************************!*\
  !*** external "Reactv16" ***!
  \***************************/
(module) {

module.exports = Reactv16;

/***/ }

/******/ 	});
/************************************************************************/
/******/ 	// The module cache
/******/ 	var __webpack_module_cache__ = {};
/******/ 	
/******/ 	// The require function
/******/ 	function __webpack_require__(moduleId) {
/******/ 		// Check if module is in cache
/******/ 		var cachedModule = __webpack_module_cache__[moduleId];
/******/ 		if (cachedModule !== undefined) {
/******/ 			return cachedModule.exports;
/******/ 		}
/******/ 		// Create a new module (and put it into the cache)
/******/ 		var module = __webpack_module_cache__[moduleId] = {
/******/ 			// no module.id needed
/******/ 			// no module.loaded needed
/******/ 			exports: {}
/******/ 		};
/******/ 	
/******/ 		// Execute the module function
/******/ 		if (!(moduleId in __webpack_modules__)) {
/******/ 			delete __webpack_module_cache__[moduleId];
/******/ 			var e = new Error("Cannot find module '" + moduleId + "'");
/******/ 			e.code = 'MODULE_NOT_FOUND';
/******/ 			throw e;
/******/ 		}
/******/ 		__webpack_modules__[moduleId](module, module.exports, __webpack_require__);
/******/ 	
/******/ 		// Return the exports of the module
/******/ 		return module.exports;
/******/ 	}
/******/ 	
/************************************************************************/
/******/ 	/* webpack/runtime/compat get default export */
/******/ 	(() => {
/******/ 		// getDefaultExport function for compatibility with non-harmony modules
/******/ 		__webpack_require__.n = (module) => {
/******/ 			var getter = module && module.__esModule ?
/******/ 				() => (module['default']) :
/******/ 				() => (module);
/******/ 			__webpack_require__.d(getter, { a: getter });
/******/ 			return getter;
/******/ 		};
/******/ 	})();
/******/ 	
/******/ 	/* webpack/runtime/define property getters */
/******/ 	(() => {
/******/ 		// define getter functions for harmony exports
/******/ 		__webpack_require__.d = (exports, definition) => {
/******/ 			for(var key in definition) {
/******/ 				if(__webpack_require__.o(definition, key) && !__webpack_require__.o(exports, key)) {
/******/ 					Object.defineProperty(exports, key, { enumerable: true, get: definition[key] });
/******/ 				}
/******/ 			}
/******/ 		};
/******/ 	})();
/******/ 	
/******/ 	/* webpack/runtime/hasOwnProperty shorthand */
/******/ 	(() => {
/******/ 		__webpack_require__.o = (obj, prop) => (Object.prototype.hasOwnProperty.call(obj, prop))
/******/ 	})();
/******/ 	
/******/ 	/* webpack/runtime/make namespace object */
/******/ 	(() => {
/******/ 		// define __esModule on exports
/******/ 		__webpack_require__.r = (exports) => {
/******/ 			if(typeof Symbol !== 'undefined' && Symbol.toStringTag) {
/******/ 				Object.defineProperty(exports, Symbol.toStringTag, { value: 'Module' });
/******/ 			}
/******/ 			Object.defineProperty(exports, '__esModule', { value: true });
/******/ 		};
/******/ 	})();
/******/ 	
/************************************************************************/
/******/ 	
/******/ 	// startup
/******/ 	// Load entry module and return exports
/******/ 	// This entry module can't be inlined because the eval devtool is used.
/******/ 	var __webpack_exports__ = __webpack_require__("./BudgetRiskGridCustomizer/index.ts");
/******/ 	pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad = __webpack_exports__;
/******/ 	
/******/ })()
;
if (window.ComponentFramework && window.ComponentFramework.registerControl) {
	ComponentFramework.registerControl('ESV.BudgetRiskGridCustomizer', pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad.BudgetRiskGridCustomizer);
} else {
	var ESV = ESV || {};
	ESV.BudgetRiskGridCustomizer = pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad.BudgetRiskGridCustomizer;
	pcf_tools_652ac3f36e1e4bca82eb3c1dc44e6fad = undefined;
}