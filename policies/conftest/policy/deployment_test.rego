# Unit tests for deployment.rego — run with:
#   conftest verify -p policies/conftest/policy
package main

import rego.v1

good_deployment := {
	"kind": "Deployment",
	"spec": {"template": {"spec": {
		"securityContext": {"runAsNonRoot": true},
		"containers": [{
			"name": "app",
			"image": "knolx/java-demo:1.0.0",
			"resources": {
				"requests": {"cpu": "100m", "memory": "256Mi"},
				"limits": {"memory": "512Mi"},
			},
			"livenessProbe": {"httpGet": {"path": "/healthz", "port": 8080}},
			"readinessProbe": {"httpGet": {"path": "/healthz", "port": 8080}},
		}],
	}}},
}

test_compliant_deployment_passes if {
	count(deny) == 0 with input as good_deployment
}

test_latest_tag_denied if {
	bad := json.patch(good_deployment, [{
		"op": "replace",
		"path": "/spec/template/spec/containers/0/image",
		"value": "knolx/java-demo:latest",
	}])
	some msg in deny with input as bad
	contains(msg, "latest-tag")
}

test_missing_memory_limit_denied if {
	bad := json.patch(good_deployment, [{
		"op": "remove",
		"path": "/spec/template/spec/containers/0/resources/limits",
	}])
	some msg in deny with input as bad
	contains(msg, "resources.limits.memory")
}

test_missing_run_as_non_root_denied if {
	bad := json.patch(good_deployment, [{
		"op": "remove",
		"path": "/spec/template/spec/securityContext",
	}])
	some msg in deny with input as bad
	contains(msg, "run-as-root")
}

test_missing_probes_denied if {
	bad := json.patch(good_deployment, [{
		"op": "remove",
		"path": "/spec/template/spec/containers/0/livenessProbe",
	}])
	some msg in deny with input as bad
	contains(msg, "livenessProbe")
}
