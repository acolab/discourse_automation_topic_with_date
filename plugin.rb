# frozen_string_literal: true

# name: discourse-automation-topic-with-date
# about: Adds a "Topic with Date" scriptable to discourse-automation. Creates a topic with a computed {{date}} placeholder and optional wiki support.
# version: 0.1
# authors: ACoLab
# url: https://github.com/acolab/discourse_automation_topic_with_date
# required_version: 2.7.0

after_initialize do
  DiscourseAutomation::Scriptable.add("topic_with_date") do
    version 1

    field :title, component: :text, required: true, accepts_placeholders: true
    field :body, component: :post, required: true, accepts_placeholders: true
    field :category, component: :category, required: true
    field :tags, component: :tags
    field :wiki, component: :boolean
    field :date_offset, component: :text
    field :date_format, component: :text

    placeholder :date

    triggerables %i[recurring point_in_time recurring_nth_weekday]

    script do |context, fields, automation|
      date_offset = fields.dig("date_offset", "value") || "0"
      date_format = fields.dig("date_format", "value").presence || "%d/%m/%Y"
      computed_date = (Date.today + date_offset.to_i).strftime(date_format)

      placeholders = (context["placeholders"] || {}).merge({ date: computed_date })

      topic_raw = utils.apply_placeholders(fields.dig("body", "value"), placeholders)
      title = utils.apply_placeholders(fields.dig("title", "value"), placeholders)

      category_id = fields.dig("category", "value")
      category = Category.find_by(id: category_id)
      if !category
        DiscourseAutomation::Logger.warn("category of id: `#{category_id}` was not found")
        next
      end

      tags = fields.dig("tags", "value") || []

      post_creator = PostCreator.new(
        Discourse.system_user,
        raw: topic_raw,
        title: title,
        category: category.id,
        tags: tags,
      )
      new_post = post_creator.create

      if new_post.blank? || post_creator.errors.present?
        DiscourseAutomation::Logger.error(
          "Failed to create topic '#{title}': #{post_creator.errors.full_messages.join(", ")}",
        )
        next
      end

      if fields.dig("wiki", "value")
        new_post.revise(Discourse.system_user, wiki: true)
      end
    end
  end

  module DiscourseAutomationTopicWithDate
    # Schedules automations on a recurring "Nth weekday of the month" basis
    # (eg. the 3rd Tuesday), which discourse-automation's built-in "recurring"
    # trigger cannot express since its monthly frequency only repeats on the
    # same day-of-month as the start date.
    module RecurringNthWeekday
      ORDINALS = { "first" => 1, "second" => 2, "third" => 3, "fourth" => 4, "last" => -1 }
      WEEKDAYS = {
        "monday" => "MO",
        "tuesday" => "TU",
        "wednesday" => "WE",
        "thursday" => "TH",
        "friday" => "FR",
        "saturday" => "SA",
        "sunday" => "SU",
      }

      def self.setup_pending_automation(automation, fields, previous_fields)
        start_date = fields.dig("start_date", "value")
        ordinal = fields.dig("ordinal", "value")
        weekday = fields.dig("weekday", "value")

        if !start_date || !ordinal || !weekday
          automation.pending_automations.destroy_all
          return
        end

        previous_start_date = previous_fields&.dig("start_date", "value")
        previous_ordinal = previous_fields&.dig("ordinal", "value")
        previous_weekday = previous_fields&.dig("weekday", "value")

        if previous_start_date != start_date || previous_ordinal != ordinal ||
             previous_weekday != weekday
          automation.pending_automations.destroy_all
        elsif automation.pending_automations.present?
          return
        end

        start_date = Time.parse(start_date)
        now = Time.zone.now
        byday = "#{ORDINALS.fetch(ordinal)}#{WEEKDAYS.fetch(weekday)}"

        # The window must cover both `now` and `start_date` (whichever set of
        # fields changed can put either one first) plus a couple of months, so
        # it always contains an occurrence past `now`, however far `start_date`
        # is from today.
        window_end = [now, start_date].max + 2.months

        next_trigger_date =
          RRule::Rule
            .new("FREQ=MONTHLY;BYDAY=#{byday}", dtstart: start_date)
            .between(start_date, window_end)
            .find { |date| date > now }

        automation.pending_automations.create!(execute_at: next_trigger_date) if next_trigger_date
      end
    end
  end

  DiscourseAutomation::Triggerable.add(:recurring_nth_weekday) do
    field :start_date, component: :date_time, required: true
    field :ordinal,
          component: :choices,
          required: true,
          extra: {
            content:
              %w[first second third fourth last].map do |id|
                {
                  id: id,
                  name: "discourse_automation.triggerables.recurring_nth_weekday.ordinals.#{id}",
                }
              end,
          }
    field :weekday,
          component: :choices,
          required: true,
          extra: {
            content:
              %w[monday tuesday wednesday thursday friday saturday sunday].map do |id|
                {
                  id: id,
                  name: "discourse_automation.triggerables.recurring_nth_weekday.weekdays.#{id}",
                }
              end,
          }

    on_update do |automation, fields, previous_fields|
      DiscourseAutomationTopicWithDate::RecurringNthWeekday.setup_pending_automation(
        automation,
        fields,
        previous_fields,
      )
    end
    on_call do |automation, fields, previous_fields|
      DiscourseAutomationTopicWithDate::RecurringNthWeekday.setup_pending_automation(
        automation,
        fields,
        previous_fields,
      )
    end

    enable_manual_trigger
  end
end
