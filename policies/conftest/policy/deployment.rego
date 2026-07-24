# Shift-left checks for Java Deployments, run with conftest (OPA) in CI or
# on a laptop — the same guardrails that Gatekeeper/Kyverno enforce at
# admission time. Requires conftest >= 0.46 (Rego v1 syntax).
#
#   conftest test workloads/ -p policies/conftest/policy
#   conftest verify -p policies/conftest/policy        # run the unit tests
package main

import rego.v1

containers contains c if {
	input.kind == "Deployment"
	some c in input.spec.template.spec.containers
}

# --- image hygiene -----------------------------------------------------------

deny contains msg if {
	some c in containers
	endswith(c.image, ":latest")
	msg := sprintf("[latest-tag] container %q uses ':latest' — pin a version", [c.name])
}

deny contains msg if {
	some c in containers
	not contains(c.image, ":")
	msg := sprintf("[latest-tag] container %q has no image tag (implicit ':latest') — pin a version", [c.name])
}

# --- resources: the JVM sizes its heap from what the cgroup allows ------------

deny contains msg if {
	some c in containers
	not c.resources.requests.cpu
	msg := sprintf("[resources] container %q must set resources.requests.cpu", [c.name])
}

deny contains msg if {
	some c in containers
	not c.resources.requests.memory
	msg := sprintf("[resources] container %q must set resources.requests.memory", [c.name])
}

deny contains msg if {
	some c in containers
	not c.resources.limits.memory
	msg := sprintf("[resources] container %q must set resources.limits.memory — without it the JVM sizes its heap from node memory and risks OOMKill", [c.name])
}

# --- security: Java base images default to root --------------------------------

deny contains msg if {
	input.kind == "Deployment"
	not input.spec.template.spec.securityContext.runAsNonRoot
	msg := "[run-as-root] pod must set securityContext.runAsNonRoot: true"
}

# --- probes: slow JVM startup, deadlocked JVMs ---------------------------------

deny contains msg if {
	some c in containers
	not c.livenessProbe
	msg := sprintf("[probes] container %q must define a livenessProbe", [c.name])
}

deny contains msg if {
	some c in containers
	not c.readinessProbe
	msg := sprintf("[probes] container %q must define a readinessProbe", [c.name])
}
