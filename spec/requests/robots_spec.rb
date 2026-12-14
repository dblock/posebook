# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Crawler rules', :aggregate_failures, type: :request do
  # Returns the Disallow rules of the group that names the crawler, or of the wildcard group.
  def disallowed(body, crawler)
    groups = body.split(/\n{2,}/).map { |group| [directives(group, 'User-agent'), directives(group, 'Disallow')] }
    named = groups.find { |agents, _| agents.include?(crawler) }
    (named || groups.find { |agents, _| agents == ['*'] }).last
  end

  def directives(group, name)
    group.lines.filter_map { |line| line.strip[/\A#{name}: (.+)\z/, 1] }
  end

  before { get '/robots.txt' }

  it 'lets search engines and link previews read public pages but not account pages' do
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('text/plain')
    %w[Googlebot bingbot facebookexternalhit].each do |crawler|
      rules = disallowed(response.body, crawler)
      expect(rules).to include('/session', '/profile', '/password', '/invitation', '/programs/*/apply')
      expect(rules).not_to include('/', '/programs', '/venues', '/participants')
    end
  end

  it 'turns away the bulk crawlers seen in production' do
    %w[Bytespider meta-webindexer CrolBot SemrushBot].each do |crawler|
      expect(disallowed(response.body, crawler)).to eq(['/'])
    end
  end
end
