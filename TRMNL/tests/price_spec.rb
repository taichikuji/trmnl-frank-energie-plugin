RSpec.describe "Frank Energie prices" do
  layout_names = %w[full half_horizontal half_vertical quadrant]
  now = "2026-12-02T18:30:00Z"
  schedule = ->(from, till, price) do
    {from: "2026-12-#{from}:00.000Z", till: "2026-12-#{till}:00.000Z", marketPrice: price,
      marketPriceTax: 0, sourcingMarkupPrice: 0, energyTaxPrice: 0}
  end
  zero = schedule.call("02T18:00", "02T19:00", 0)
  negative = schedule.call("02T18:00", "02T19:00", -0.15)
  yesterday = schedule.call("01T18:00", "01T19:00", 7)
  malformed = zero.merge(marketPriceTax: nil)
  reversed = schedule.call("02T19:00", "02T18:00", 8)

  {
    "actual zero" => [[zero], "€0"],
    "negative price" => [[negative], "€-0.15"],
    "gap in today’s prices" => [[schedule.call("02T17:00", "02T18:00", 1), schedule.call("02T19:00", "02T20:00", 2)], "Price data unavailable"],
    "stale day" => [[yesterday], "Price data unavailable"],
    "incomplete price" => [[malformed], "Price data unavailable"],
    "invalid interval" => [[reversed], "Price data unavailable"],
    "mixed response" => [[yesterday, malformed, reversed, zero], "€0"]
  }.each do |scenario, (prices, expected)|
    layout_names.each do |view|
      it "handles #{scenario} in #{view}" do
        data = {data: {marketPrices: {electricityPrices: prices, gasPrices: []}}}
        screen = trmnl.render(view: view, now: now, data: data, variables: {
          trmnl: {user: {time_zone_iana: "Etc/GMT-1", utc_offset: 3600}}
        })
        expect(screen).to have_text(expected)
        expect(screen).to have_no_text("€7")
        expect(screen).to have_no_text("€8")
        if expected == "Price data unavailable"
          expect(screen).to have_no_text("€0")
        else
          expect(screen).to have_text("Now")
        end
      end
    end
  end

  %w[electricity gas].each do |resource|
    layout_names.each do |view|
      it "shows Spanish copy and the same prices for #{resource} in #{view}" do
        data = {data: {marketPrices: {electricityPrices: [negative], gasPrices: [zero]}}}
        variables = {trmnl: {user: {time_zone_iana: "Etc/GMT-1", utc_offset: 3600},
          plugin_settings: {custom_fields_values: {resource_type: resource, language: "es"}}}}
        screen = trmnl.render(view: view, now: now, data: data, variables: variables)
        expect(screen).to have_text(resource == "gas" ? "€0" : "€-0.15")
        expect(screen).to have_text("Ahora")
        expect(screen).to have_no_text("Daily average")
        expect(screen).to have_no_text("Price data unavailable")

        empty = trmnl.render(view: view, now: now, data: {}, variables: variables)
        expect(empty).to have_text("Precios no disponibles")
        expect(empty).to have_no_text("€0")
      end
    end
  end

  {
    "nl" => ["Stroom", "Stroomprijs", "Nu", "Geen prijzen beschikbaar"],
    "fr" => ["Électricité", "Prix de l’électricité", "Actuel", "Prix indisponibles"]
  }.each do |language, (resource_label, heading, now_label, empty_label)|
    layout_names.each do |view|
      it "shows #{language} copy and keeps the negative price in #{view}" do
        data = {data: {marketPrices: {electricityPrices: [negative], gasPrices: []}}}
        variables = {trmnl: {user: {time_zone_iana: "Etc/GMT-1", utc_offset: 3600},
          plugin_settings: {custom_fields_values: {language: language}}}}
        screen = trmnl.render(view: view, now: now, data: data, variables: variables)
        heading_text = if view == "quadrant"
          resource_label
        elsif language == "fr" && view == "half_vertical"
          "Tarif élec."
        else
          heading
        end
        expect(screen).to have_text(heading_text)
        expect(screen).to have_text(now_label)
        expect(screen).to have_text("€-0.15")

        empty = trmnl.render(view: view, now: now, data: {}, variables: variables)
        expect(empty).to have_text(empty_label)
        expect(empty).to have_no_text("€0")
      end
    end
  end

  it "falls back to English for an unsupported language" do
    screen = trmnl.render(view: "quadrant", now: now, data: {}, variables: {
      trmnl: {plugin_settings: {custom_fields_values: {language: "de"}}}
    })
    expect(screen).to have_text("Price data unavailable")
  end
end
