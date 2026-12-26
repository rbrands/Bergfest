"""Build ARM deployment parameters from the non-secret GitHub configuration."""

import json
import os
import sys


REQUIRED_KEYS = {
    "appResourceGroupName",
    "functionAppName",
    "parameters",
}


def prepare(deployment_config):
    missing = REQUIRED_KEYS.difference(deployment_config)
    if missing:
        raise ValueError(f"Missing deployment configuration keys: {sorted(missing)}")

    parameters = deployment_config["parameters"]
    if not isinstance(parameters, dict):
        raise ValueError("The deployment parameters must be a JSON object.")
    parameter_resource_group = parameters.get("appResourceGroupName")
    if parameter_resource_group != deployment_config["appResourceGroupName"]:
        raise ValueError(
            "appResourceGroupName in deployment configuration and Bicep "
            "parameters must match exactly."
        )

    return {
        "$schema": (
            "https://schema.management.azure.com/schemas/2019-04-01/"
            "deploymentParameters.json#"
        ),
        "contentVersion": "1.0.0.0",
        "parameters": {
            name: {"value": value}
            for name, value in parameters.items()
        },
    }


if __name__ == "__main__":
    try:
        config = json.loads(os.environ["BERGFEST_DEPLOYMENT_CONFIG"])
        with open("infra/main.ci.parameters.json", "w", encoding="utf-8") as file:
            json.dump(prepare(config), file, indent=2)
            file.write("\n")
    except (KeyError, OSError, TypeError, ValueError, json.JSONDecodeError) as error:
        print(f"Parameter preparation failed: {error}", file=sys.stderr)
        raise SystemExit(1)
