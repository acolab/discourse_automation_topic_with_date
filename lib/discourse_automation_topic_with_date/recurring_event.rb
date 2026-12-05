# frozen_string_literal: true

module DiscourseAutomationTopicWithDate
  # Schedules automations announcing a recurring event: the start date is the
  # first event, and the automation triggers the script's `days_in_advance`
  # before each event.
  #
  # discourse-automation's built-in "recurring" trigger can't do this: it
  # always triggers on its own dates, and its monthly frequency can't express
  # patterns like "the 3rd Thursday".
  module RecurringEvent
    REPEATS = %w[weekly monthly_same_occurrence monthly_last].freeze

    # Indexed by Time#wday, which starts on Sunday
    RRULE_WEEKDAYS = %w[SU MO TU WE TH FR SA].freeze

    # Saving any of these fields reschedules the automation
    SCHEDULE_FIELD_NAMES = %w[start_date repeats weeks_interval timezone days_in_advance].freeze

    def self.valid_timezone?(timezone)
      timezone.present? && ActiveSupport::TimeZone[timezone].present?
    end

    def self.valid_weeks_interval?(weeks_interval)
      weeks_interval.blank? || weeks_interval.to_s.match?(/\A[1-9]\d*\z/)
    end

    # Which occurrence of its weekday `date` is in its month, from 1 to 5
    def self.occurrence_in_month(date)
      (date.day - 1) / 7 + 1
    end

    def self.last_occurrence_in_month?(date)
      (date + 7.days).month != date.month
    end

    # Returns why the start date can't be the first event, as a symbol, or
    # nil when it can.
    def self.start_date_error(start_date:, repeats:, timezone:)
      local_start_date = start_date.in_time_zone(timezone)

      case repeats
      when "monthly_same_occurrence"
        :fifth_occurrence if occurrence_in_month(local_start_date) == 5
      when "monthly_last"
        :not_last_occurrence if !last_occurrence_in_month?(local_start_date)
      end
    end

    # The weekday, the occurrence and the time of day are computed in
    # `timezone`, so the trigger keeps the same local time across daylight
    # saving changes and picks the weekday as seen locally, not in UTC.
    def self.next_trigger_date(
      start_date:,
      repeats:,
      weeks_interval:,
      timezone:,
      days_in_advance:,
      now:
    )
      local_start_date = start_date.in_time_zone(timezone)
      weeks_interval = weeks_interval.presence&.to_i || 1

      # The window must cover both `now` and `start_date` (whichever set of
      # fields changed can put either one first) plus the longest gap between
      # two events and the advance, so it always contains an event whose
      # trigger date is past `now`, however far `start_date` is from today.
      window_end =
        [now, local_start_date].max + 2.months + weeks_interval.weeks + days_in_advance.days

      RRule::Rule
        .new(
          rrule(repeats: repeats, weeks_interval: weeks_interval, start_date: local_start_date),
          dtstart: local_start_date,
          tzid: timezone,
        )
        .between(local_start_date, window_end)
        .map { |event_date| event_date - days_in_advance.days }
        .find { |trigger_date| trigger_date > now }
    end

    def self.rrule(repeats:, weeks_interval:, start_date:)
      weekday = RRULE_WEEKDAYS.fetch(start_date.wday)

      case repeats
      when "weekly"
        "FREQ=WEEKLY;INTERVAL=#{weeks_interval};BYDAY=#{weekday}"
      when "monthly_same_occurrence"
        "FREQ=MONTHLY;BYDAY=#{occurrence_in_month(start_date)}#{weekday}"
      when "monthly_last"
        "FREQ=MONTHLY;BYDAY=-1#{weekday}"
      end
    end

    # `fields` holds both the trigger's and the script's fields, which is
    # how the trigger reads the script's `days_in_advance`.
    def self.setup_pending_automation(automation, fields, previous_fields)
      start_date = fields.dig("start_date", "value")
      repeats = fields.dig("repeats", "value")
      weeks_interval = fields.dig("weeks_interval", "value")
      timezone = fields.dig("timezone", "value")
      days_in_advance = fields.dig("days_in_advance", "value")

      if !start_date || !REPEATS.include?(repeats) || !valid_weeks_interval?(weeks_interval) ||
           !valid_timezone?(timezone) || !EventDate.valid_days_in_advance?(days_in_advance)
        automation.pending_automations.destroy_all
        return
      end

      schedule_changed =
        SCHEDULE_FIELD_NAMES.any? do |name|
          fields.dig(name, "value") != previous_fields&.dig(name, "value")
        end

      if schedule_changed
        automation.pending_automations.destroy_all
      elsif automation.pending_automations.present?
        return
      end

      next_trigger_date =
        next_trigger_date(
          start_date: Time.parse(start_date),
          repeats: repeats,
          weeks_interval: weeks_interval,
          timezone: timezone,
          days_in_advance: days_in_advance.to_i,
          now: Time.zone.now,
        )

      automation.pending_automations.create!(execute_at: next_trigger_date) if next_trigger_date
    end
  end
end
