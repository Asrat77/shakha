# frozen_string_literal: true

module Shakha
  class Session < ::ApplicationRecord
    self.table_name = "shakha_sessions"

    belongs_to :user, class_name: "Shakha::User", optional: true

    before_create :generate_token

    EXCHANGE_CODE_TTL = 60.seconds
    SLIDING_TOUCH_INTERVAL = 1.minute

    scope :active, -> { where(arel_table[expiry_anchor].gt(Shakha.config.session_lifetime.ago)) }

    def self.for(user)
      active.where(user: user).order(created_at: :desc, id: :desc)
    end

    # @api private
    # With sliding expiration a session lives session_lifetime past its last
    # use (updated_at); otherwise past its creation.
    def self.expiry_anchor
      Shakha.config.session_sliding_expiration ? :updated_at : :created_at
    end

    def expired?
      expires_at <= Time.current
    end

    def expires_at
      public_send(self.class.expiry_anchor) + Shakha.config.session_lifetime
    end

    # @api private
    # Records a use of the session when sliding expiration is on. Writes at
    # most once per SLIDING_TOUCH_INTERVAL; returns whether it wrote.
    def slide_expiration!
      return false unless Shakha.config.session_sliding_expiration
      return false if updated_at > SLIDING_TOUCH_INTERVAL.ago

      touch
      true
    end

    # @api private
    # Issues a short-lived, single-use code the frontend swaps for the session
    # token, so the token itself never travels in a redirect URL.
    def generate_exchange_code!
      update_columns(
        exchange_code: SecureRandom.urlsafe_base64(32),
        exchange_code_expires_at: EXCHANGE_CODE_TTL.from_now
      )
      exchange_code
    end

    # @api private
    # Redeems a code for its session, atomically clearing it so a code can be
    # used at most once even under concurrent requests.
    def self.exchange(code)
      return nil if code.blank?

      session = active.where(exchange_code: code)
                      .where("exchange_code_expires_at > ?", Time.current).first
      return nil unless session

      claimed = where(id: session.id).where.not(exchange_code: nil)
                .update_all(exchange_code: nil, exchange_code_expires_at: nil)
      claimed == 1 ? session : nil
    end

    private

    def generate_token
      self.token ||= SecureRandom.urlsafe_base64(32)
    end
  end
end
