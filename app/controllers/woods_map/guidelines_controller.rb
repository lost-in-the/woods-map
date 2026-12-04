# frozen_string_literal: true

module WoodsMap
  # The engine's copy of the component boards (C1 to C5), rendered from the
  # same partials every page uses, so the canvas and the engine cannot drift.
  # Works without an index: the bar then shows "no index". With one, the bar
  # reads the same generation, build comparison and freshness as every page.
  class GuidelinesController < ApplicationController
    def show
      with_repository { |repository| @freshness = repository.freshness }
    rescue WoodsMap::Repository::Unavailable
      @generation = nil
    end
  end
end
