# schema.org JSON-LD, which search engines and AI assistants read to tell
# what a page is about.
module StructuredDataHelper
  def json_ld(data)
    tag.script(data.to_json.html_safe, type: "application/ld+json")
  end

  # The app and the company that runs it (as the terms name it), for the
  # homepage.
  def texthyper_structured_data
    config = Rails.configuration.texthyper
    organization = {
      "@type": "Organization",
      "@id": "#{landing_url}#organization",
      name: "Killbridge Ventures",
      legalName: "Killbridge Ventures Pte. Ltd.",
      address: { "@type": "PostalAddress", addressCountry: "SG" },
      founder: { "@type": "Person", name: "Marc Köhlbrugge", sameAs: [ "https://x.com/marckohlbrugge" ] },
      sameAs: [ config.source_url ].compact
    }
    application = {
      "@type": "SoftwareApplication",
      name: "Texthyper",
      url: landing_url,
      description: "A read-it-later app: save articles, highlight the ideas worth keeping, and share them with Claude, ChatGPT and other AI assistants.",
      applicationCategory: "ReferenceApplication",
      operatingSystem: "Web, iOS, iPadOS, Android",
      image: "#{request.base_url}/og-image-yellow.png",
      offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
      publisher: { "@id": "#{landing_url}#organization" },
      sameAs: [ config.app_store_url, config.play_store_url, config.chrome_web_store_url, config.source_url ].compact_blank
    }

    json_ld({ "@context": "https://schema.org", "@graph": [ organization, application ] })
  end
end
