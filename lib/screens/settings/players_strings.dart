import '../../core/l10n.dart';

/// Strings of the players screen and the player dialogs.
extension PlayersStrings on L10n {
  String get playersIntro => t(
        'New results are saved for the current player. Tap a player to make them current.',
        'নতুন ফলাফল বর্তমান খেলোয়াড়ের নামে সংরক্ষিত হয়। কাউকে বর্তমান খেলোয়াড় করতে তার নামে ট্যাপ করুন।',
      );
  String get playersEmptyTitle => t('No players yet', 'এখনও কোনো খেলোয়াড় নেই');
  String get playersEmptyMessage => t(
        "Add players to keep each person's results and personal bests apart.",
        'প্রত্যেকের ফলাফল আর ব্যক্তিগত সেরা আলাদা রাখতে খেলোয়াড় যোগ করুন।',
      );
  String get playersAdd => t('Add player', 'খেলোয়াড় যোগ করুন');
  String get playersNameLabel => t('Name', 'নাম');
  String get playersNameHint => t('e.g. Taskin', 'যেমন: তাসকিন');
  String get playersNameEmpty => t('Enter a name', 'একটি নাম লিখুন');
  String get playersNameTaken =>
      t('There is already a player with this name', 'এই নামে একজন খেলোয়াড় আগে থেকেই আছে');
  String get playersRenameTitle => t('Rename player', 'খেলোয়াড়ের নাম বদলান');
  String playersDeleteTitle(String name) => t('Remove $name?', '$name-কে সরাবেন?');
  String playersDeleteMessage(int results) => results == 0
      ? t('They have no saved results.', 'তার কোনো সংরক্ষিত ফলাফল নেই।')
      : t(
          results == 1
              ? 'Their 1 past result stays in your history under this name.'
              : 'Their $results past results stay in your history under this name.',
          'এই নামে তার আগের ${digits('$results')}টি ফলাফল ইতিহাসে থেকে যাবে।',
        );
  String playersRemoved(String name) => t('Removed $name', '$name-কে সরানো হয়েছে');
  String playersRenamed(String name) => t('Renamed to $name', 'নাম বদলে $name রাখা হয়েছে');
  String get playersCurrent => t('Current', 'বর্তমান');
  String get playersMakeCurrent => t('Make current', 'বর্তমান করুন');
  String playersStats(int count, String? best) {
    if (count == 0 || best == null) return t('No results yet', 'এখনও কোনো ফলাফল নেই');
    return t(
      count == 1 ? '1 result · best $best' : '$count results · best $best',
      '${digits('$count')}টি ফলাফল · সেরা $best',
    );
  }

  String get playersNoneHint => t('Results are saved without a name', 'ফলাফল কোনো নাম ছাড়াই সংরক্ষিত হবে');
  String get playersReorder => t('Drag to reorder', 'টেনে ক্রম বদলান');
  String playersMoreFor(String name) => t('More options for $name', '$name-এর আরও অপশন');
  String playersRowSemantics(String name, bool current, String stats) => t(
        '$name${current ? ', current player' : ''}. $stats.',
        '$name${current ? ', বর্তমান খেলোয়াড়' : ''}। $stats।',
      );
}
