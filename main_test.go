// Copyright 2022 Paul Greenberg greenpau@outlook.com
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

package main

import (
	"testing"

	"github.com/caddyserver/caddy/v2"
)

func TestCompanionModulesAreRegistered(t *testing.T) {
	for _, id := range []string{
		"caddy.storage.consul",
		"security.credential_authenticators.consul",
		"security.credential_authenticators.dynamodb",
		"security.credential_authenticators.sqlite",
		"security.documents_stores.dynamodb",
		"security.documents_stores.sqlite",
		"security.identity_providers.consul",
		"security.identity_providers.dynamodb",
		"security.identity_providers.sqlite",
		"security.identity_stores.consul",
		"security.identity_stores.dynamodb",
		"security.identity_stores.sqlite",
		"security.messaging.dynamodb",
		"security.messaging.sqlite",
		"security.oauth_login_stores.consul",
		"security.oauth_login_stores.dynamodb",
		"security.oauth_login_stores.sqlite",
		"security.refresh_stores.consul",
		"security.refresh_stores.dynamodb",
		"security.refresh_stores.sqlite",
		"security.registration_workflows.dynamodb",
		"security.registration_workflows.sqlite",
		"security.secrets.consul",
		"security.secrets.dynamodb",
		"security.secrets.sqlite",
	} {
		if _, err := caddy.GetModule(id); err != nil {
			t.Error(err)
		}
	}
}
