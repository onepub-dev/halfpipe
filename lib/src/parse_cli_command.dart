/* Copyright (C) S. Brett Sutton - All Rights Reserved
 * Unauthorized copying of this file, via any medium is strictly prohibited
 * Proprietary and confidential
 * Written by Brett Sutton <bsutton@onepub.dev>, Jan 2022
 */

import 'package:dcli_core/dcli_core.dart' hide RunException;

import 'command_exception.dart';
import 'qarg.dart';

/// Class to parse a OS command, contained in a string, which we need to pass
/// into the dart Process.start method as a application name and a series
/// of arguments.
class ParsedCliCommand {
  /// The commdand that we parsed from the command line
  late String cmd;

  /// The args that we parsed from the command line
  var args = <String>[];

  /// The escape character use for command lines
  static const escapeCharacter = '^';

  ///
  ParsedCliCommand(String command, String? workingDirectory) {
    workingDirectory ??= pwd;
    if (!exists(workingDirectory)) {
      throw CommandException(
        command,
        -1,
        "The workingDirectory ${truepath(workingDirectory)} doesn't exists.",
      );
    }
    final qargs = _parse(command);
    args = _expandGlobs(qargs, workingDirectory);
  }

  /// Passes an explicit argument list to the process without shell-like
  /// trimming, quote removal, tilde substitution, or glob expansion.
  ParsedCliCommand.fromArgList(
    this.cmd,
    List<String> rawArgs,
    String? workingDirectory,
  ) {
    workingDirectory ??= pwd;
    if (!exists(workingDirectory)) {
      throw CommandException(
        '$cmd ${rawArgs.join(' ')}',
        -1,
        "The workingDirectory ${truepath(workingDirectory)} doesn't exists.",
      );
    }

    args = List<String>.of(rawArgs);
  }

  /// parses the given command breaking them done into words
  List<QArg> _parse(String commandLine) {
    final parts = <QArg>[];

    // Scan literal runs by UTF-16 code unit, allocating a buffer only for
    // words containing quotes or escape markers. This avoids repeatedly
    // copying the entire word as each character is appended.
    final length = commandLine.length;
    var i = 0;
    while (i < length) {
      if (commandLine.codeUnitAt(i) == 0x20) {
        i++;
        continue;
      }

      StringBuffer? word;
      var chunkStart = i;
      var quote = 0;
      var wasQuoted = false;
      var started = false;

      while (i < length) {
        final char = commandLine.codeUnitAt(i);
        if (quote == 0 && char == 0x20) {
          break;
        }
        if (char == escapeCharacter.codeUnitAt(0)) {
          (word ??= StringBuffer()).write(commandLine.substring(chunkStart, i));
          // The escaped code unit belongs to the next literal run.
          chunkStart = ++i;
          if (i < length) {
            started = true;
            i++;
          }
          continue;
        }
        if (char == quote && quote != 0 ||
            quote == 0 && (char == 0x22 || char == 0x27)) {
          (word ??= StringBuffer()).write(commandLine.substring(chunkStart, i));
          if (quote == 0) {
            quote = char;
            wasQuoted = true;
            started = true;
          } else {
            quote = 0;
          }
          chunkStart = ++i;
          continue;
        }
        started = true;
        i++;
      }

      if (started) {
        final tail = commandLine.substring(chunkStart, i);
        parts.add(
          QArg.fromParsed(
            word == null ? tail : (word..write(tail)).toString(),
            wasQuoted: wasQuoted,
          ),
        );
      }
    }

    if (parts.isEmpty) {
      throw CommandException(
        commandLine,
        -1,
        'The string did not contain a command.',
      );
    }
    cmd = parts[0].arg;

    if (parts.length > 1) {
      return parts.sublist(1);
    } else {
      return <QArg>[];
    }
  }

  ///
  /// to emulate bash and support what most cli apps support we expand
  /// globs.
  /// Any argument that contains *, ? or [ will
  /// be expanded.
  /// See https://github.com/onepub-dev/dcli/issues/56
  ///
  List<String> _expandGlobs(List<QArg> qargs, String? workingDirectory) {
    final expanded = <String>[];

    for (final qarg in qargs) {
      if (qarg.wasQuoted!) {
        expanded.add(qarg.arg);
      } else {
        expanded.addAll(qarg.expandGlob(workingDirectory));
      }
    }
    return expanded;
  }
}
