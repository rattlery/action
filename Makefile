.PHONY: gate

gate:
	uvx --from actionlint-py==1.7.12.25 actionlint
	uvx zizmor@1.33.1 --pedantic .github action.yml
	uvx yamllint@1.38.0 --strict --config-file .config/yamllint.yml .
	npx --yes markdownlint-cli2@0.23.3 --config .config/markdownlint.jsonc "**/*.md" "#node_modules"
	uvx typos@1.50.3 --config .config/typos.toml
	bash tests/publish_test.sh
	bash tests/prove_test.sh
	bash tests/test_test.sh
	bash tests/contracts_test.sh
	bash tests/update_test.sh
