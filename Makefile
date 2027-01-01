all: serve

profile:
	docker run -it --rm \
		--platform=linux/amd64 \
		--volume="$(shell pwd):/srv/jekyll" \
		-p 4000:4000 -p 35729:35729 jekyll/jekyll \
		jekyll build --profile
serve:
	docker run -it --rm \
		--platform=linux/amd64 \
		--volume="$(shell pwd):/srv/jekyll" \
		-p 4000:4000 -p 35729:35729 jekyll/jekyll \
		sh -c "git config --system --add safe.directory '*' && \
				bundle config set --local path 'vendor/bundle' && \
				bundle install && \
				bundle exec jekyll serve \
				--host 0.0.0.0 \
				--trace \
				--incremental \
				--livereload \
				--force_polling true"

build:
	docker run -it --rm \
		--volume="$(shell pwd):/srv/jekyll" \
		jekyll/jekyll \
		sh -c "git config --system --add safe.directory '*' && \
				jekyll build --trace"

lint-link:
	bash ./scripts/internal-link.sh

lint-redirect:
	bash ./scripts/redirect.sh

.PHONY: all serve build lint-link lint-redirect
