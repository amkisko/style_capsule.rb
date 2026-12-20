.PHONY: release lint test properties mutate bench-load bench-fiber

release:
	ruby usr/bin/release.rb

lint:
	bundle exec rubocop
	bundle exec rbs validate

test: lint properties
	bundle exec polyrun parallel-rspec --workers 5 --merge-failures

properties:
	bundle exec polyrun --suite properties property run --seed 42

mutate:
	mkdir -p tmp
	bundle exec polyrun --suite properties mutate --output tmp/mutation-properties.json
	bundle exec polyrun --suite cache mutate --output tmp/mutation-cache.json

bench-load:
	env -u BUNDLE_PATH bundle exec ruby benchmarks/load.rb

bench-fiber:
	env -u BUNDLE_PATH SCENARIO=fiber bundle exec ruby benchmarks/load.rb
