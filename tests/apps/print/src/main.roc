app [grants, main] { pf: platform "../../../../platform/main.roc" }

import pf.Grants
import pf.Print
import pf.Tea
import pf.TeaUi as Ui

grants = Grants.use([Grants.print])

## Each button prints a document. The last text of the window is the latest answer.
main : Tea.Program(Model, Msg)
main = Tea.program({ init, update, view })

## What to print: the title and the document.
Order : { title : Str, document : Print.Document }

Model : {
	answer : Str,
	has_card : Bool,
}

Msg : [
	PrintOrder(Order),
	PrintTwo,
	ToggleCard,
	PrintWide,
	Printed(Str, Try(Print.Answer, Print.ShowError)),
	WidePrinted(Try(Print.Answer, Print.ShowError)),
]

init : () -> (Model, Tea.Cmd(Msg))
init = || ({ answer: "Nothing asked", has_card: Bool.False }, Tea.none())

# tag::print-sender[]
print_order : Order -> Tea.Cmd(Msg)
print_order = |{ title, document }|
	Tea.send(Print.show(document, { title, orientation: Portrait }), |answer| Printed(title, answer))

# end::print-sender[]

update : Model, Msg -> (Model, Tea.Cmd(Msg))
update = |model, msg| match msg {
	PrintOrder(order) => (model, print_order(order))
	PrintTwo => (model, Tea.batch([print_order({ title: "First", document: card }), print_order({ title: "Second", document: tall })]))
	ToggleCard => ({ ..model, has_card: !model.has_card }, Tea.none())
	PrintWide => (
		{ ..model, has_card: Bool.True },
		Tea.send(Print.show(card, { title: "Wide", orientation: Landscape }), |res| WidePrinted(res)),
	)
	Printed(title, answer) => (
		{
			..model,
			answer: match answer {
				Ok(Printed) => "Printed ${title}"
				Ok(Canceled) => "Canceled ${title}"
				Err(TooLarge) => "${title} is too long to print."
				Err(NotPrinted) => "macOS could not print ${title}."
				Err(why) => "${title} was not printed: ${Str.inspect(why)}"
			},
		},
		Tea.none(),
	)
	WidePrinted(answer) => ({ ..model, answer: "Wide: ${Str.inspect(answer)}" }, Tea.none())
}

# tag::print-card[]
card : Print.Document
card = Print.of([
	Heading("Ada Lovelace"),
	Text("Mathematician.\nWrites about the Analytical Engine."),
	Print.rows([{ heading: "What", cell: |(what, _)| what }, { heading: "Where", cell: |(_, place)| place, share: 2 }], [("Home", "London"), ("Work", "Marylebone")]),
])

# end::print-card[]

## Three hundred people take several pages, and their headings stand on each.
people : Print.Document
people = {
	columns : List(Print.Column(U64))
	columns = [{ heading: "Name", cell: |n| "Person ${n.to_str()}" }, { heading: "Number", cell: |n| n.to_str(), align: Trailing }]
	numbers : List(U64)
	numbers = List.repeat({}, 300).map_with_index(|_, index| index + 1)
	Print.of([Heading("People"), Print.rows(columns, numbers), PageBreak, Text("That was everyone.")])
}

## A row of 60 lines is taller than a page.
tall : Print.Document
tall = {
	lines = List.repeat({}, 60).map_with_index(|_, index| "line ${(index + 1).to_str()}")
	Print.of([Print.rows([{ heading: "Note", cell: |text| text }], [Str.join_with(lines, "\n"), "after"])])
}

nobody : List(Str)
nobody = []

orders : List(Order)
orders = [
	{ title: "Card", document: card },
	{ title: "People", document: people },
	{ title: "Tall", document: tall },
	{ title: "Nothing", document: Print.of([]) },
	{ title: "Nobody", document: Print.of([Print.rows([{ heading: "Name", cell: |name| name }], nobody)]) },
	{ title: "Word", document: Print.of([Print.rows([{ heading: "Word", cell: |text| text }, { heading: "Beside", cell: |_| "beside" }], [Str.repeat("abcdefghij", 40)]), Text("after")]) },
	{ title: "Hebrew", document: Print.of([Text("שלום עולם")]) },
	{ title: "Emoji", document: Print.of([Text("👩‍👩‍👧 family")]) },
	{ title: "Everything", document: Print.of([Text(Str.repeat("a", 300_000))]) },
]

view : Model -> Tea.View(Msg)
view = |model| Ui.vstack(
	{ spacing: 10, padding: All(12) },
	[
		Ui.menu_bar({ file: [Ui.menu_action({ title: "Print…", key: Key(Ui.command_key("p")), on_run: PrintOrder({ title: "Card", document: card }) })] }, []),
		Ui.vstack({}, orders.map(|order| Ui.button(order.title, { on_press: PrintOrder(order) }))),
		Ui.button("Two at Once", { on_press: PrintTwo }),
		Ui.button("Show Card", { on_press: ToggleCard }),
		if model.has_card {
			shown_card()
		} else {
			Ui.empty()
		},
		Ui.text(model.answer, {}),
	],
)

shown_card : () -> Tea.View(Msg)
shown_card = || Ui.vstack(
	{},
	[
		Ui.button("Print Wide", { on_press: PrintWide }),
	],
)
