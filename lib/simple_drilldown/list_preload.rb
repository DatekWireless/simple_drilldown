# frozen_string_literal: true

module SimpleDrilldown
  # Preloads what the fields of a record list read, in one pass over the whole list.  list_includes and a
  # field's :include option join for filtering and ordering, and do not load the associations.
  module ListPreload
    extend ActiveSupport::Concern

    included do
      class_attribute :c_list_preload, default: []
    end

    class_methods do
      # Associations to preload for every listed record.  A field's :preload option adds its own, only when
      # the field is shown.
      def list_preload(*list_preload)
        self.c_list_preload = list_preload.flatten
      end
    end

    private

    # populate_list runs once for each leaf of the summary tree, so the preload follows it, over all leaves.
    def populate_and_preload_list(conditions, includes)
      populate_list(conditions, includes, @result, [])
      # Flat, as the preloader takes symbols and hashes but not an array of a symbol and an array.
      preloads = [*c_list_preload, *@search.fields.map { |field| c_fields[field.to_sym]&.[](:preload) }]
                 .flatten.compact
      return if preloads.empty?

      ActiveRecord::Associations::Preloader.new(records: get_records(@result), associations: preloads).call
    end
  end
end
