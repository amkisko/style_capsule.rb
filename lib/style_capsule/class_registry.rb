# frozen_string_literal: true

module StyleCapsule
  # Registry for tracking classes that include StyleCapsule modules
  #
  # This provides a Rails-friendly way to track classes without using ObjectSpace,
  # which can be problematic with certain gems (e.g., Faker) that override Class#name.
  #
  # Classes are automatically registered when they include StyleCapsule::Component
  # or StyleCapsule::ViewComponent.
  #
  # @example
  #   # Classes are automatically registered when they include modules
  #   class MyComponent < ApplicationComponent
  #     include StyleCapsule::Component  # Automatically registered
  #   end
  #
  #   # Iterate over registered classes
  #   StyleCapsule::ClassRegistry.each do |klass|
  #     klass.clear_css_cache if klass.respond_to?(:clear_css_cache)
  #   end
  #
  #   # Clear registry (useful in development when classes are reloaded)
  #   StyleCapsule::ClassRegistry.clear
  class ClassRegistry
    @classes = {} # rubocop:disable ThreadSafety/MutableClassInstanceVariable -- access serialized by @lock
    @lock = Mutex.new

    class << self
      # Register a class that includes a StyleCapsule module
      #
      # @param klass [Class] The class to register
      # @return [void]
      def register(klass)
        name = registered_name(klass)
        @lock.synchronize { @classes[name] = klass } if name
      end

      # Remove a class from the registry
      #
      # @param klass [Class] The class to unregister
      # @return [void]
      def unregister(klass)
        @lock.synchronize { @classes.delete_if { |_, candidate| candidate.equal?(klass) } }
      end

      # Iterate over all registered classes
      #
      # Prunes invalid entries on each call (linear in registry size). The set of StyleCapsule
      # components is typically small, so this stays cheap compared to ObjectSpace scans.
      #
      # @yield [Class] Each registered class
      # @return [void]
      def each
        return enum_for(:each) unless block_given?

        snapshot = @lock.synchronize { @classes.values }
        snapshot.each do |klass|
          if registered_name(klass)
            yield klass
          else
            unregister(klass)
          end
        end
      end

      # Get all registered classes
      #
      # @return [Array<Class>] Array of registered classes
      def all
        # Filter out invalid classes
        each.to_a
      end

      # Clear the registry
      #
      # Useful in development when classes are reloaded.
      #
      # @return [void]
      def clear
        @lock.synchronize { @classes.clear }
      end

      # Get the number of registered classes
      #
      # @return [Integer]
      def count
        each.count
      end

      private

      def registered_name(klass)
        return if klass.nil? || klass.singleton_class?
        name = klass.name
        name unless name.to_s.strip.empty?
      rescue
        # Some components override Class#name with an incompatible signature.
        nil
      end
    end
  end
end
