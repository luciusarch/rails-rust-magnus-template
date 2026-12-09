# frozen_string_literal: true

require "rbconfig"
require "timeout"

module SubprocessWatchdog
  Result = Struct.new(:exitstatus, :termsig, :timed_out, :stdout, :stderr, :elapsed_s, keyword_init: true) do
    def success?
      !timed_out && termsig.nil? && exitstatus == 0
    end
  end

  module_function

  def run_ruby_subprocess(code, env: {}, timeout_seconds: 20)
    out_r, out_w = IO.pipe
    err_r, err_w = IO.pipe

    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    deadline = start_time + timeout_seconds

    pid = Process.spawn(
      env.transform_keys(&:to_s).transform_values(&:to_s),
      RbConfig.ruby,
      "-e",
      code,
      chdir: Rails.root.to_s,
      out: out_w,
      err: err_w
    )

    out_w.close
    err_w.close

    stdout_buf = +""
    stderr_buf = +""
    out_reader = Thread.new { stdout_buf << out_r.read }
    err_reader = Thread.new { stderr_buf << err_r.read }

    status = nil
    timed_out = false

    loop do
      waited_pid, wait_status = Process.waitpid2(pid, Process::WNOHANG)
      if waited_pid
        status = wait_status
        break
      end

      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        timed_out = true
        begin
          Process.kill("KILL", pid)
        rescue Errno::ESRCH
          # Already exited concurrently
        end
        _, status = Process.waitpid2(pid)
        break
      end

      sleep 0.01
    end

    out_reader.join(2)
    err_reader.join(2)

    elapsed_s = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time

    Result.new(
      exitstatus: status&.exitstatus,
      termsig: status&.termsig,
      timed_out: timed_out,
      stdout: stdout_buf,
      stderr: stderr_buf,
      elapsed_s: elapsed_s
    )
  ensure
    out_w.close if out_w && !out_w.closed?
    err_w.close if err_w && !err_w.closed?
    out_r.close if out_r && !out_r.closed?
    err_r.close if err_r && !err_r.closed?
  end
end
