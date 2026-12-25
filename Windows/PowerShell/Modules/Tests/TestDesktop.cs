using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace WinuXTests
{
	/// <summary>
	/// A Windows desktop of its own for the test workers. A process on it cannot send keys or mouse
	/// input to, focus, list or move the windows of the desktop the user works on.
	/// </summary>
	public sealed class TestDesktop : IDisposable
	{
		[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
		private struct STARTUPINFO
		{
			public int cb;
			public string lpReserved;
			public string lpDesktop;
			public string lpTitle;
			public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
			public short wShowWindow, cbReserved2;
			public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
		}

		[StructLayout(LayoutKind.Sequential)]
		private struct PROCESS_INFORMATION
		{
			public IntPtr hProcess, hThread;
			public int dwProcessId, dwThreadId;
		}

		[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
		private static extern IntPtr CreateDesktopW(string name, IntPtr device, IntPtr devmode, uint flags, uint access, IntPtr security);

		[DllImport("user32.dll")]
		private static extern bool CloseDesktop(IntPtr desktop);

		[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
		private static extern bool CreateProcessW(string application, StringBuilder commandLine, IntPtr processSecurity, IntPtr threadSecurity,
			bool inheritHandles, uint flags, IntPtr environment, string directory, ref STARTUPINFO startup, out PROCESS_INFORMATION process);

		[DllImport("kernel32.dll")]
		private static extern IntPtr GetStdHandle(int handle);

		[DllImport("kernel32.dll")]
		private static extern uint ResumeThread(IntPtr thread);

		[DllImport("kernel32.dll")]
		private static extern bool CloseHandle(IntPtr handle);

		private const uint GENERIC_ALL = 0x10000000;
		private const uint CREATE_SUSPENDED = 0x4, CREATE_NEW_CONSOLE = 0x10;
		private const int STARTF_USESHOWWINDOW = 0x1, STARTF_USESTDHANDLES = 0x100, STD_INPUT_HANDLE = -10;

		private IntPtr handle;

		public string Name { get; private set; }

		public TestDesktop(string name)
		{
			handle = CreateDesktopW(name, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
			if (handle == IntPtr.Zero) throw new Win32Exception();
			Name = name;
		}

		/// <summary>
		/// Start-Process -WindowStyle Hidden with both outputs redirected, on this desktop. Whatever the
		/// process starts lands on this desktop too.
		/// </summary>
		public Process Start(string filePath, string arguments, string workingDirectory, string outputPath, string errorPath)
		{
			const FileShare share = FileShare.ReadWrite | FileShare.Delete | FileShare.Inheritable;
			using (var output = new FileStream(outputPath, FileMode.Create, FileAccess.Write, share))
			using (var error = new FileStream(errorPath, FileMode.Create, FileAccess.Write, share))
			{
				var startup = new STARTUPINFO();
				startup.cb = Marshal.SizeOf(typeof(STARTUPINFO));
				startup.lpDesktop = Name;
				startup.dwFlags = STARTF_USESHOWWINDOW | STARTF_USESTDHANDLES;
				startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
				startup.hStdOutput = output.SafeFileHandle.DangerousGetHandle();
				startup.hStdError = error.SafeFileHandle.DangerousGetHandle();

				PROCESS_INFORMATION created;
				var commandLine = new StringBuilder("\"" + filePath + "\" " + arguments);
				if (!CreateProcessW(filePath, commandLine, IntPtr.Zero, IntPtr.Zero, true, CREATE_SUSPENDED | CREATE_NEW_CONSOLE,
					IntPtr.Zero, workingDirectory, ref startup, out created)) throw new Win32Exception();
				try
				{
					// Suspended until .NET holds a handle of its own, or the exit code of a process that
					// ends at once could not be read.
					Process process = Process.GetProcessById(created.dwProcessId);
					GC.KeepAlive(process.SafeHandle);
					return process;
				}
				finally
				{
					ResumeThread(created.hThread);
					CloseHandle(created.hThread);
					CloseHandle(created.hProcess);
				}
			}
		}

		public void Dispose()
		{
			if (handle == IntPtr.Zero) return;
			CloseDesktop(handle);
			handle = IntPtr.Zero;
		}
	}
}
