# frozen_string_literal: true

# Guards every Coop at Night / Night Violet / High Contrast (AAA) / Daylight
# palette and its colour-vision safe overlay in map.css against WCAG 2.1
# contrast regressions (AA >= 4.5, AAA >= 7.0, UI controls >= 3.0), and ensures
# dark --stripe stays darker than --raised so hovering an even row always lifts.
# Every theme names the five Harness grounds (canvas, surface, raised, stripe,
# field) as literal colours, and every role is checked on each of them.
RSpec.describe WoodsMap::Assets do
  let(:map_css) { File.read(File.expand_path('../../app/assets/stylesheets/woods_map/map.css', __dir__)) }
  let(:roles) { %w[bright text mut dim select link mod hot risk fresh stopped] }
  let(:grounds) { %w[canvas surface raised stripe field] }
  let(:surfaces) { grounds + %w[page panel bg ground2 hover] }

  def parse_block(selector)
    body = map_css[/^#{Regexp.escape(selector)}\{\n(.*?)^\}/m, 1]
    raise "Missing CSS block for #{selector}" unless body

    body.scan(/--([\w-]+):(#[0-9A-Fa-f]{6})/).to_h
  end

  def resolved_theme(base_selector, overlay_selector = nil)
    tokens = parse_block(base_selector)
    tokens.merge!(parse_block(overlay_selector)) if overlay_selector
    tokens
  end

  def luminance(hex)
    channels = hex.delete('#').scan(/../).map { |c| c.to_i(16) / 255.0 }
    r, g, b = channels.map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
    (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
  end

  def contrast(foreground, background)
    light, dark = [luminance(foreground), luminance(background)].minmax.reverse
    (light + 0.05) / (dark + 0.05)
  end

  def contrast_failures(colours, floor)
    failures = {}
    surfaces.each do |surface|
      bg = colours.fetch(surface)
      roles.each do |role|
        ratio = contrast(colours.fetch(role), bg).round(2)
        failures["#{role} on #{surface}"] = ratio if ratio < floor
      end
      ctrl = contrast(colours.fetch('control'), bg).round(2)
      failures["control on #{surface}"] = ctrl if ctrl < 3.0
    end
    %w[mod risk select].each do |chip_role|
      ratio = contrast(colours.fetch('bg'), colours.fetch(chip_role)).round(2)
      failures["bg on #{chip_role} chip"] = ratio if ratio < floor
    end
    failures
  end

  [
    ['Coop at Night (default)', '.wm', nil, 4.5],
    ['Night Violet', '.wm[data-theme=violet]', nil, 4.5],
    ['High Contrast Dark (AAA)', '.wm[data-theme=hc]', nil, 7.0],
    ['Daylight', '.wm[data-theme=light]', nil, 4.5],
    ['Coop at Night + CVD', '.wm', '.wm[data-cvd=on]', 4.5],
    ['Night Violet + CVD', '.wm[data-theme=violet]', '.wm[data-theme=violet][data-cvd=on]', 4.5],
    ['High Contrast Dark + CVD (AAA)', '.wm[data-theme=hc]', '.wm[data-theme=hc][data-cvd=on]', 7.0],
    ['Daylight + CVD', '.wm[data-theme=light]', '.wm[data-theme=light][data-cvd=on]', 4.5]
  ].each do |label, base_selector, overlay_selector, floor|
    it "meets #{floor}:1 text, chip, and 3:1 control contrast in #{label}" do
      colours = resolved_theme(base_selector, overlay_selector)
      expect(contrast_failures(colours, floor)).to eq({})
    end
  end

  it 'names the five Harness grounds as literal colours in every theme' do
    %w[.wm .wm[data-theme=violet] .wm[data-theme=hc] .wm[data-theme=light]].each do |selector|
      expect(parse_block(selector).keys).to include(*grounds)
    end
  end

  it 'keeps dark --stripe strictly darker than --raised so hovering an even row lifts' do
    %w[.wm .wm[data-theme=violet] .wm[data-theme=hc]].each do |selector|
      colours = parse_block(selector)
      expect(luminance(colours.fetch('stripe'))).to be < luminance(colours.fetch('raised'))
    end
  end
end
