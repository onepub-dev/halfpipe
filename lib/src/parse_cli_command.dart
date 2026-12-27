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

    /// The word we are adding characters to, null when between words.
    String? currentWord;
    var wasQuoted = false;

    /// The quote character that we are currently inside of, if any.
    String? quote;
    var escaped = false;

    void endWord() {
      if (currentWord != null) {
        parts.add(QArg.fromParsed(currentWord!, wasQuoted: wasQuoted));
      }
      currentWord = null;
      wasQuoted = false;
    }

    for (var i = 0; i < commandLine.length; i++) {
      final char = commandLine[i];

      if (escaped) {
        currentWord = (currentWord ?? '') + char;
        escaped = false;
      } else if (char == escapeCharacter) {
        escaped = true;
      } else if (quote != null) {
        /// Everything, including the other type of quote, is literal
        /// until we see the matching quote.
        if (char == quote) {
          quote = null;
        } else {
          currentWord = currentWord! + char;
        }
      } else if (char == ' ') {
        endWord();
      } else if (char == '"' || char == "'") {
        /// Quoted text is part of the current word, as it is in bash.
        quote = char;
        wasQuoted = true;
        currentWord ??= '';
      } else {
        currentWord = (currentWord ?? '') + char;
      }
    }
    endWord();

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
