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

  require_relative "lib/discourse_automation_topic_with_date/recurring_nth_weekday"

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
    field :timezone,
          component: :text,
          required: true,
          validator: ->(timezone) do
            if !DiscourseAutomationTopicWithDate::RecurringNthWeekday.valid_timezone?(timezone)
              I18n.t(
                "discourse_automation.triggerables.recurring_nth_weekday.invalid_timezone",
                timezone: timezone,
              )
            end
          end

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
