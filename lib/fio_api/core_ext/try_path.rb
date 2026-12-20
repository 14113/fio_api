module FioAPI
  # Hash#try_path and NilClass#try_path were added by versions of this gem up to 0.0.12, and the gem
  # no longer uses them. They stay for applications that may call them, and will be removed in a future
  # version. Use Hash#dig instead.
  module TryPath
    WARNING = 'Hash#try_path from the fio_api gem is deprecated and will be removed, use Hash#dig instead'.freeze

    @warned = false

    # Print the warning once per process, so that logs are not flooded with it
    def self.warn_once
      return if @warned

      @warned = true
      # Point the warning to the code that called try_path
      Kernel.warn(WARNING, uplevel: 2)
    end
  end
end

class Hash
  # Try provided path on hash
  #
  # == Parameters:
  # args::
  #   Keys of hash you want to try
  #
  # == Returns:
  #   Value or nil if key does not exist
  #
  def try_path(*args)
    FioAPI::TryPath.warn_once
    value = self
    args.each { |arg_name| value = value.nil? ? nil : value[arg_name] }
    value
  end
end

class NilClass
  def try_path(*_args)
    FioAPI::TryPath.warn_once
    nil
  end
end
