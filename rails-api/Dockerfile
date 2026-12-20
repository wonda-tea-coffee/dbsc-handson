FROM ruby:4.0.10
WORKDIR /app
COPY Gemfile* ./
RUN bundle install
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
