import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/period_bar.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/overhead/overhead_rules.dart';
import '../../domain/profit/period.dart';

/// "Consumíveis e ferramentas" (RF-TECH-67): what was spent in each month, and the tools at home.
/// [month] is `YYYY-MM`; this one when it is not given.
class OverheadsPage extends ConsumerStatefulWidget {
  const OverheadsPage({super.key, this.month});

  final String? month;

  @override
  ConsumerState<OverheadsPage> createState() => _OverheadsPageState();
}

class _OverheadsPageState extends ConsumerState<OverheadsPage> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Period _start() {
    try {
      if (widget.month case final month?) return Period.month(YearMonth.parse(month));
    } on FormatException {
      // An old or mistyped link: this month.
    }
    return Period.month(today().yearMonth);
  }

  @override
  Widget build(BuildContext context) {
    final isRegister = _tabs.index == 1;
    return Scaffold(
      appBar: AppBar(
        title: const Text(TechStrings.overheads),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Gastos'),
            Tab(text: 'As minhas ferramentas'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          FocusScope.of(context).unfocus();
          unawaited(context.push(Routes.newOverhead(isTool: isRegister)));
        },
        icon: const Icon(Icons.add),
        label: Text(isRegister ? 'Nova ferramenta' : 'Novo gasto'),
      ),
      body: AsyncDocs(
        value: ref.watch(overheadsProvider),
        builder: (context, expenses) => TabBarView(
          controller: _tabs,
          children: [
            _Expenses(expenses, start: _start()),
            _Register(expenses),
          ],
        ),
      ),
    );
  }
}

class _Expenses extends StatefulWidget {
  const _Expenses(this.expenses, {required this.start});

  final DocList<TechOverheadExpense> expenses;
  final Period start;

  @override
  State<_Expenses> createState() => _ExpensesState();
}

class _ExpensesState extends State<_Expenses> with AutomaticKeepAliveClientMixin {
  static const _filters = {TechOverheadKind.consumable: 'Consumíveis', TechOverheadKind.tool: 'Ferramentas'};

  final _query = TextEditingController();
  late Period _month = widget.start;
  TechOverheadKind? _kind;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isSearch = _query.text.trim().isNotEmpty;
    final found = [
      for (final expense in OverheadRules.current(widget.expenses.docs))
        if ((_kind == null || expense.value.kind == _kind) &&
            (isSearch ? OverheadRules.matches(expense.value, _query.text) : _month.contains(expense.value.spentOn)))
          expense,
    ];
    return ListView.builder(
      // The last one stays clear of the button.
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: found.isEmpty ? 2 : found.length + 1,
      itemBuilder: (context, index) => index == 0
          ? _header(isSearch: isSearch)
          : found.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(isSearch ? 'Nada encontrado.' : 'Sem gastos neste mês.')),
            )
          : OverheadTile(found[index - 1]),
    );
  }

  Widget _header({required bool isSearch}) {
    final all = widget.expenses.docs.map((expense) => expense.value);
    final month = OverheadRules.totals(all, _month);
    final year = OverheadRules.totals(all, Period.year(_month.year));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Semantics(
            container: true,
            child: TextField(
              controller: _query,
              decoration: InputDecoration(
                hintText: 'Procurar em todos os meses',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: isSearch
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Limpar a pesquisa',
                        onPressed: () => setState(_query.clear),
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Tudo'),
                selected: _kind == null,
                onSelected: (_) => setState(() => _kind = null),
              ),
              for (final MapEntry(key: kind, value: label) in _filters.entries)
                ChoiceChip(
                  label: Text(label),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
        ),
        InvalidNotice(widget.expenses.invalid),
        if (!isSearch) ...[
          PeriodBar(period: _month, onChanged: (month) => setState(() => _month = month)),
          AmountRow('Consumíveis', PtFormat.money(month.consumables)),
          AmountRow('Ferramentas', PtFormat.money(month.tools)),
          AmountRow('Total do mês', PtFormat.money(month.consumables + month.tools), isStrong: true),
          Semantics(
            container: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Em ${_month.year}: ${PtFormat.money(year.consumables)} em consumíveis e '
                '${PtFormat.money(year.tools)} em ferramentas',
              ),
            ),
          ),
          const Divider(),
        ],
      ],
    );
  }
}

/// What the owner has, for the warranties and to know it (docs/04-domain/consumables-and-tools.md).
class _Register extends StatefulWidget {
  const _Register(this.expenses);

  final DocList<TechOverheadExpense> expenses;

  @override
  State<_Register> createState() => _RegisterState();
}

class _RegisterState extends State<_Register> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    List<Doc<TechOverheadExpense>> tools({required bool gone}) => [
      for (final expense in widget.expenses.docs)
        if (OverheadRules.isInRegister(expense.value, gone: gone)) expense,
    ];
    final (here, gone) = (tools(gone: false), tools(gone: true));
    if (here.isEmpty && gone.isEmpty && widget.expenses.invalid == 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Ainda não há ferramentas. As que registar aparecem aqui, com a data da compra e a garantia.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 88),
      children: [
        InvalidNotice(widget.expenses.invalid),
        for (final tool in here) OverheadTile(tool, isRegister: true),
        if (gone.isNotEmpty) const SectionTitle('Já não tenho'),
        for (final tool in gone) OverheadTile(tool, isRegister: true),
      ],
    );
  }
}

class OverheadTile extends StatelessWidget {
  const OverheadTile(this.expense, {super.key, this.isRegister = false});

  final Doc<TechOverheadExpense> expense;

  /// In the register of tools: with the warranty and the notes.
  final bool isRegister;

  @override
  Widget build(BuildContext context) {
    final TechOverheadExpense(
      :kind,
      :description,
      :quantity,
      :totalCents,
      :spentOn,
      :store,
      :notes,
      :warrantyUntil,
      :gone,
    ) = expense.value;
    return ListTile(
      leading: Icon(
        kind == TechOverheadKind.tool ? Icons.handyman_outlined : Icons.water_drop_outlined,
        semanticLabel: TechStrings.overheadKinds[kind],
      ),
      title: Row(
        children: [
          Flexible(child: Text(quantity == 1 ? description : '$quantity × $description')),
          if (expense.pending) const PendingIcon(),
        ],
      ),
      subtitle: Text(
        [
          [PtFormat.date(spentOn), ?store].join(' · '),
          if (isRegister && gone != null)
            '${TechStrings.goneReasons[gone.reason]} a ${PtFormat.date(gone.on)}'
          else if (isRegister && warrantyUntil != null)
            OverheadRules.isInWarranty(expense.value, today())
                ? 'Garantia até ${PtFormat.date(warrantyUntil)}'
                : 'Garantia acabou a ${PtFormat.date(warrantyUntil)}',
          if (isRegister) ?notes,
        ].join('\n'),
      ),
      trailing: Text(PtFormat.money(totalCents), style: Theme.of(context).textTheme.bodyLarge),
      onTap: () {
        FocusScope.of(context).unfocus();
        unawaited(context.push(Routes.overhead(expense.id)));
      },
    );
  }
}
