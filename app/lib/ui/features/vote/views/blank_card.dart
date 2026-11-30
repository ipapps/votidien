import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';

const _rippleOnWhite = Color(0x1F002395);
const _rippleOnBlue = Color(0x33FFFFFF);

/// The blank vote, under the candidates. Like a card, a tap picks it and a
/// second tap lets it go. It reads like the names of the candidates.
class BlankCard extends StatelessWidget {
  const BlankCard({required this.selected, super.key});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? baroWhite : baroBlue;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? baroBlue : baroWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: selected ? baroBlue : baroLine, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashFactory: InkRipple.splashFactory,
          splashColor: selected ? _rippleOnBlue : _rippleOnWhite,
          highlightColor: Colors.transparent,
          onTap: () => context.read<VoteBloc>().add(const VoteBlankPicked()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Center(
              child: Text(
                'Vote blanc',
                style: candidateNameStyle(color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
