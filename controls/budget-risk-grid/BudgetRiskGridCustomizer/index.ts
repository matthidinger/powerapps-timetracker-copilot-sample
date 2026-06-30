import { IInputs, IOutputs } from "./generated/ManifestTypes";
import { cellRendererOverrides } from "./customizers/CellRendererOverrides";
import { PAOneGridCustomizer } from "./types";
import * as React from "react";

export class BudgetRiskGridCustomizer implements ComponentFramework.ReactControl<IInputs, IOutputs> {
  constructor() {
    // Empty
  }

  public init(
    context: ComponentFramework.Context<IInputs>,
    notifyOutputChanged: () => void,
    state: ComponentFramework.Dictionary
  ): void {
    const eventName = context.parameters.EventName.raw;
    if (eventName) {
      const customizer: PAOneGridCustomizer = { cellRendererOverrides };
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      (context as any).factory.fireEvent(eventName, customizer);
    }
  }

  public updateView(context: ComponentFramework.Context<IInputs>): React.ReactElement {
    return React.createElement(React.Fragment);
  }

  public getOutputs(): IOutputs {
    return {};
  }

  public destroy(): void {
    // Add code to cleanup control if necessary
  }
}
