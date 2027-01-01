/**
 * Read-only table of the Bundle page: a fixed head, rows of equal height and a
 * thin grid. Clicking a title sorts by its column, a second click reverses the
 * order. Values are written with `textContent`.
 *
 * @license GPL v2.0 License
 * @author F4Jonatas
 *
 * @example
 * var table = new DataTable( element, {
 *     note:     'Text above the table', // or a DOM node
 *     columns:  [{ key: 'name', width: 150 }, { key: 'value' }],
 *     scroll:   function( area ) {}, // gives the area its scrollbar
 *     unscroll: function( area ) {}  // removes it
 * });
 *
 * table.show([{ name: 'a', value: '1' }], 'Text shown when there are no rows' );
 */
(function() {

	/**
	 * Creates an element.
	 * @param {string} tag
	 * @param {string} [className]
	 * @param {string} [text]
	 * @returns {HTMLElement}
	 */
	function node( tag, className, text ) {
		var element = document.createElement( tag );

		if ( className ) element.className = className;
		if ( text !== undefined ) element.textContent = text;

		return element;
	}


	/**
	 * Numbers come first, compared as numbers; the rest is compared as text
	 * without case.
	 * @param {*} a
	 * @param {*} b
	 * @returns {number}
	 */
	function compare( a, b ) {
		var x = a !== '' && !isNaN( Number( a )),
			y = b !== '' && !isNaN( Number( b ));

		if ( x && y ) return a - b;
		if ( x !== y ) return x ? -1 : 1;

		return String( a ).toLowerCase().localeCompare( String( b ).toLowerCase() );
	}


	/**
	 * @constructor
	 * @param {HTMLElement} host - Positioned element with an `id`; the table fills it.
	 * @param {Object} options - `note` (text or DOM node), `columns` (`key`, and
	 * `width` in pixels for the ones that do not share the rest), `scroll` and
	 * `unscroll`.
	 */
	window.DataTable = function( host, options ) {
		var columns    = options.columns,
			rows       = [],
			empty      = '',
			sortKey    = null,
			descending = false;

		var bar    = node( 'div', 'dt-bar' ),
			count  = node( 'span', 'dt-count' ),
			head   = node( 'table', 'dt-grid dt-head' ),
			frame  = node( 'div', 'dt-frame' ),
			body   = node( 'div', 'dt-body' ),
			titles = [];


		/** Gives a table the widths of the columns. */
		function widths( table ) {
			var group = node( 'colgroup' );

			for ( var i = 0; i < columns.length; i++ ) {
				var column = node( 'col' );

				if ( columns[ i ].width ) column.style.width = columns[ i ].width + 'px';
				group.appendChild( column );
			}

			table.appendChild( group );
		}


		/** Rows in the chosen order; rows that tie keep the order received. */
		function ordered() {
			if ( sortKey === null ) return rows;

			return rows.map( function( row, index ) {
				return { row: row, index: index };
			}).sort( function( a, b ) {
				var order = compare( a.row[ sortKey ], b.row[ sortKey ] );

				return ( descending ? -order : order ) || a.index - b.index;
			}).map( function( item ) {
				return item.row;
			});
		}


		function draw() {
			var sorted = ordered();

			for ( var i = 0; i < columns.length; i++ ) {
				titles[ i ].textContent = columns[ i ].key === sortKey ? ( descending ? '\u25BC' : '\u25B2' ) : '';
			}

			count.textContent = sorted.length ? sorted.length + ( sorted.length === 1 ? ' record' : ' records' ) : '';

			while ( body.firstChild ) body.removeChild( body.firstChild );

			if ( !sorted.length ) {
				body.appendChild( node( 'div', 'dt-empty', empty ));
			}
			else {
				var table = node( 'table', 'dt-grid' ),
					rest  = node( 'tbody' );

				widths( table );

				for ( var r = 0; r < sorted.length; r++ ) {
					var line = node( 'tr' );

					for ( var c = 0; c < columns.length; c++ ) {
						var value = sorted[ r ][ columns[ c ].key ],
							cell  = node( 'td', '', value );

						cell.title = value;
						line.appendChild( cell );
					}

					rest.appendChild( line );
				}

				table.appendChild( rest );
				body.appendChild( table );
			}

			options.scroll( body );
		}


		/** Adds the title of a column, which sorts by it. */
		function title( row, key ) {
			var cell  = node( 'th', '', key ),
				arrow = node( 'span', 'dt-sort' );

			cell.appendChild( arrow );
			cell.onclick = function() {
				descending = sortKey === key && !descending;
				sortKey    = key;
				draw();
			};

			titles.push( arrow );
			row.appendChild( cell );
		}


		host.className += ' dt';
		body.id = host.id + '-body';

		var note = node( 'span', 'dt-note' );

		if ( typeof options.note === 'string' ) note.textContent = options.note;
		else if ( options.note )                note.appendChild( options.note );

		bar.appendChild( count );
		bar.appendChild( note );

		widths( head );

		var row = node( 'tr' );

		for ( var i = 0; i < columns.length; i++ ) title( row, columns[ i ].key );

		head.appendChild( node( 'tbody' )).appendChild( row );
		frame.appendChild( body );

		host.appendChild( bar );
		host.appendChild( head );
		host.appendChild( frame );


		/**
		 * Shows rows. The host must be visible, so that its height can be read.
		 * @param {Array} data - Objects with the keys of the columns.
		 * @param {string} message - Shown when there are no rows.
		 */
		this.show = function( data, message ) {
			rows  = data;
			empty = message;
			draw();
		};

		/** Makes the next `show` start at the first row. */
		this.top = function() {
			options.unscroll( body );
		};
	};
})();
