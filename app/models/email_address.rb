# An address as typed on the sign-in form, checked for the slips that keep
# its code from arriving: a domain with no real ending (name@gmail,
# name@gmailxom) and a near miss of a common provider (name@gmai.com).
# Incomplete addresses are refused (User validates #complete?); a near miss
# is only a suggestion, since the address as typed may be right.
class EmailAddress
  # The providers people sign up with, most used first: ties go to the
  # earlier one. A domain on this list is never corrected.
  DOMAINS = %w[
    gmail.com icloud.com outlook.com hotmail.com yahoo.com proton.me protonmail.com
    me.com mac.com live.com msn.com aol.com ymail.com googlemail.com pm.me duck.com
    fastmail.com hey.com gmx.com gmx.net gmx.de web.de mail.com zoho.com posteo.de
    tutamail.com tuta.io passmail.com passmail.net simplelogin.com anonaddy.com addy.io
    qq.com 163.com 126.com naver.com yandex.ru mail.ru comcast.net
    hotmail.co.uk hotmail.fr yahoo.co.uk yahoo.fr orange.fr free.fr laposte.net
  ].freeze

  # Real endings that are usually a clipped .com.
  CLIPPED_COM = %w[co cm om].freeze

  # The longest address mail can go to (RFC 5321). The checks below get slow
  # on long input, and anyone can post some.
  MAX_LENGTH = 254

  attr_reader :address, :local, :domain

  def initialize(address)
    @address = address.to_s.strip.downcase
    @local, _, @domain = @address.rpartition("@")
  end

  def complete?
    !too_long? && PublicSuffix.valid?(domain, default_rule: nil)
  end

  # The address with its domain corrected, or nil when it looks right.
  def suggestion
    return if too_long? || local.empty? || domain.empty? || DOMAINS.include?(domain)

    if corrected = known_completion || nearest_domain || completions.first
      "#{local}@#{corrected}"
    end
  end

  private
    def too_long?
      address.length > MAX_LENGTH
    end

    # What an incomplete domain was probably meant to be: acme.con → acme.com,
    # gmail → gmail.com, pete.simplelogin → pete.simplelogin.com.
    def completions
      return [] if complete?

      clipped = domain.sub(/\.([a-z]+)\z/) { ".com" if distance($1, "com") <= 1 }
      [ clipped, "#{domain}.com" ].uniq.select { |candidate| candidate != domain && PublicSuffix.valid?(candidate, default_rule: nil) }
    end

    # A completion at a provider on the list, subdomains included.
    def known_completion
      completions.find { |candidate| DOMAINS.include?(PublicSuffix.domain(candidate)) }
    end

    def nearest_domain
      [ domain, *completions ].each do |typed|
        nearest = DOMAINS
          .reject { |known| other_country?(typed, known) }
          .map { |known| [ known, distance(typed, known) ] }
          .select { |known, steps| steps <= (known.length >= 8 ? 2 : 1) }
          .min_by(&:last)
        return nearest.first if nearest
      end
      nil
    end

    # yahoo.de and gmx.at are real; only a clipped .com is worth asking about.
    def other_country?(typed, known)
      typed == domain && complete? && known.split(".").first == domain.split(".").first && !CLIPPED_COM.include?(domain.split(".").last)
    end

    # Optimal string alignment: insertions, deletions, substitutions, and
    # swaps of two neighbouring letters each count as one step.
    def distance(a, b)
      rows = Array.new(a.length + 1) { |i| Array.new(b.length + 1) { |j| i.zero? ? j : (j.zero? ? i : 0) } }

      (1..a.length).each do |i|
        (1..b.length).each do |j|
          cost = a[i - 1] == b[j - 1] ? 0 : 1
          rows[i][j] = [ rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + cost ].min
          rows[i][j] = [ rows[i][j], rows[i - 2][j - 2] + 1 ].min if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]
        end
      end

      rows[a.length][b.length]
    end
end
