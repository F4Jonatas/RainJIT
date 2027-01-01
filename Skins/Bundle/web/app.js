/**
 * Page of the Bundle skin. The sidebar switches between the views: the list of
 * skins, the values saved in the depot and the items of the community catalog.
 * The data comes from `script.lua` through `window.bundle`.
 *
 * Every value is written with `textContent`: metadata of a skin, saved values
 * and the catalog are not trusted.
 *
 * @license GPL v2.0 License
 * @author F4Jonatas
 */
(function() {

	var view     = 'skins',  // key of `VIEWS`
		data     = {},       // by view: undefined until Lua answers, null when it failed
		query    = '',
		selected = null;     // key of the item shown in the details

	var main    = document.getElementById( 'main' ),
		content = document.getElementById( 'content' ),
		list    = document.getElementById( 'list' ),
		detail  = document.getElementById( 'detail' ),
		search  = document.getElementById( 'search-input' );

	// Sidebar item, search hint and request to Lua of each view.
	var VIEWS = {
		skins:    { item: 'nav-skins',    hint: 'Search skins',     request: 'list' },
		datasets: { item: 'nav-datasets', hint: 'Search datasets',  request: 'datasets' },
		download: { item: 'nav-download', hint: 'Search downloads', request: 'download' }
	};


	// Scrollbar of `legacyScroll`, with the look used by the other skins.
	var SCROLL = {
		width: 5, buttons: false, autoHide: true,
		colorTrack: '#1c1c1f', colorThumb: '#4a4a52',
		wheelStep: 52, keyStep: 52, pageOverlap: 52
	};


	/**
	 * Gives an area its scrollbar, or binds the existing one to the new content,
	 * keeping the position. The parent of the area sets the height.
	 * @param {HTMLElement} area
	 */
	function scrollable( area ) {
		if ( !window.legacyScroll || legacyScroll.update( area )) return;

		SCROLL.height = area.parentNode.clientHeight;
		legacyScroll.scrollbar( area.id, SCROLL );
	}


	/**
	 * Removes the scrollbar of an area, so that it starts again at the top.
	 * @param {HTMLElement} area
	 */
	function unscrollable( area ) {
		if ( window.legacyScroll ) legacyScroll.destroy( area );
	}


	var REPOSITORY = 'https://github.com/F4Jonatas/RainJIT/';


	/**
	 * Tells whether an address can be opened in the browser. `script.lua` checks
	 * it again before opening.
	 * @param {*} url
	 * @returns {boolean}
	 */
	function isWeb( url ) {
		return /^https:\/\/[^\s"'<>\\]+$/.test( String( url || '' ));
	}


	/**
	 * Link that opens in the browser. It does not click the row around it.
	 * @param {string} url - Left out unless it is a `https` address.
	 * @param {string} text
	 * @param {string} title - Tooltip.
	 * @param {string} [className]
	 * @returns {HTMLElement}
	 */
	function link( url, text, title, className ) {
		var element = document.createElement( 'a' );

		if ( isWeb( url )) element.href = url;
		if ( className ) element.className = className;

		element.textContent = text;
		element.title = title;
		element.onclick = function( event ) { event.stopPropagation(); };

		return element;
	}


	/**
	 * Text with a link in the middle of it.
	 * @param {string} before
	 * @param {HTMLElement} anchor
	 * @param {string} after
	 * @returns {DocumentFragment}
	 */
	function sentence( before, anchor, after ) {
		var fragment = document.createDocumentFragment();

		fragment.appendChild( document.createTextNode( before ));
		fragment.appendChild( anchor );
		fragment.appendChild( document.createTextNode( after ));

		return fragment;
	}


	// Shown above the list of the Download view.
	document.getElementById( 'note' ).appendChild( sentence(
		'Want to share a skin? ',
		link( REPOSITORY + 'issues/new?template=submit.yml', 'Submit it', 'Open the submission form' ),
		' to the catalog.'
	));


	// Saved values of the Datasets view.
	var table = new DataTable( document.getElementById( 'table' ), {
		note:     sentence(
			'Only information saved in ',
			link( REPOSITORY + 'blob/main/assets/doc/DEPOT-README.md', '.depot', 'How to use the depot' ),
			' files is collected here.'
		),
		columns:  [
			{ key: '#',     width: 48 },
			{ key: 'skin',  width: 130 },
			{ key: 'group', width: 96 },
			{ key: 'name',  width: 150 },
			{ key: 'value' },
			{ key: 'type',  width: 76 }
		],
		scroll:   scrollable,
		unscroll: unscrollable
	});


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
	 * Removes the children of an element.
	 * @param {HTMLElement} element
	 */
	function clear( element ) {
		while ( element.firstChild ) element.removeChild( element.firstChild );
	}


	function message( text ) {
		list.appendChild( node( 'div', 'empty', text ));
	}


	/**
	 * Tells whether a text contains the search.
	 * @param {Array} values - Texts looked into.
	 * @returns {boolean}
	 */
	function matches( values ) {
		return values.join( ' ' ).toLowerCase().indexOf( query ) !== -1;
	}


	/**
	 * Round badge with the first letter of a name.
	 * @param {string} name - Name or folder.
	 * @returns {HTMLElement}
	 */
	function badge( name ) {
		var parts = String( name ).split( '\\' );

		return node( 'span', 'badge', parts[ parts.length - 1 ].charAt( 0 ).toUpperCase() );
	}


	/**
	 * Values of a list of the catalog, or nothing when it is not a list.
	 * @param {*} value
	 * @returns {Array}
	 */
	function items( value ) {
		return Array.isArray( value ) ? value : [];
	}


	/**
	 * Short description shown below the folder of a skin.
	 * @param {Object} skin
	 * @returns {string}
	 */
	function subtitle( skin ) {
		var parts = [];

		if ( skin.name )    parts.push( skin.name );
		if ( skin.version ) parts.push(( /^\d/.test( skin.version ) ? 'v' : '' ) + skin.version );

		return parts.length ? parts.join( ' \u00B7 ' ) : skin.files.join( ', ' );
	}


	/**
	 * Item of the current view with a key: the config of a skin or the id of a
	 * download.
	 * @param {string|number|null} key
	 * @returns {Object|null}
	 */
	function find( key ) {
		var current = data[ view ],
			field   = view === 'skins' ? 'config' : 'id';

		for ( var i = 0; current && i < current.length; i++ ) {
			if ( current[ i ][ field ] === key ) return current[ i ];
		}

		return null;
	}


	/**
	 * Selects an item, or closes the details when it is already selected.
	 * @param {string|number|null} key
	 */
	function select( key ) {
		selected = ( key === selected ) ? null : key;

		renderInfo();
		renderList();
	}


	/**
	 * Row of a skin.
	 * @param {Object} skin
	 * @param {string} title - Config, or the part of it below the section.
	 * @returns {HTMLElement}
	 */
	function row( skin, title ) {
		var element = node( 'div', 'row skin' );

		if ( skin.active > 0 )          element.className += ' loaded';
		if ( skin.config === selected ) element.className += ' selected';

		var dot = node( 'span', 'dot' );
		dot.title = skin.active > 0 ? 'Loaded' : 'Not loaded';

		var edit = node( 'span', 'action edit', '\uE70F' );
		edit.title   = 'Open folder';
		edit.onclick = function( event ) {
			event.stopPropagation();
			ask( 'folder', skin.config );
		};

		element.appendChild( badge( title ));
		element.appendChild( node( 'span', 'title', title ));
		element.appendChild( node( 'span', 'sub', subtitle( skin )));
		element.appendChild( edit );
		element.appendChild( dot );
		element.onclick = function() { select( skin.config ); };

		return element;
	}


	/**
	 * The loaded skins, followed by one section for each suite (root config) with
	 * the ones that are not loaded.
	 * @param {Array} skins
	 */
	function renderSkins( skins ) {
		var loaded = [], suites = {}, names = [];

		for ( var i = 0; i < skins.length; i++ ) {
			var skin = skins[ i ];

			if ( !matches([ skin.config, skin.name || '', skin.author || '' ])) continue;

			if ( skin.active > 0 ) {
				loaded.push( skin );
				continue;
			}

			var suite = skin.config.split( '\\' )[ 0 ];

			if ( !suites.hasOwnProperty( suite )) {
				suites[ suite ] = [];
				names.push( suite );
			}

			suites[ suite ].push( skin );
		}

		if ( !loaded.length && !names.length ) {
			message( 'No skins found.' );
			return;
		}

		if ( loaded.length ) list.appendChild( node( 'div', 'section', 'Loaded' ));

		for ( var j = 0; j < loaded.length; j++ ) list.appendChild( row( loaded[ j ], loaded[ j ].config ));

		for ( var n = 0; n < names.length; n++ ) {
			var members = suites[ names[ n ] ];

			list.appendChild( node( 'div', 'section', names[ n ] ));

			for ( var k = 0; k < members.length; k++ ) {
				var path = members[ k ].config.slice( names[ n ].length + 1 );

				list.appendChild( row( members[ k ], path || names[ n ] ));
			}
		}
	}


	/**
	 * Saved values as one table, a record for each name. The search looks into
	 * every column; a record keeps its number while searching and sorting.
	 * @param {Array|null|undefined} sets - `undefined` while loading, `null` when
	 * they were not read.
	 */
	function renderDatasets( sets ) {
		var rows = [], number = 0;

		for ( var i = 0; sets && i < sets.length; i++ ) {
			var set = sets[ i ];

			for ( var j = 0; j < set.values.length; j++ ) {
				var item = set.values[ j ],
					row  = { '#': ++number, skin: set.skin, group: set.group || '', name: item.name, value: item.value, type: item.type };

				if ( matches([ row.skin, row.group, row.name, row.value, row.type ])) rows.push( row );
			}
		}

		table.show( rows, sets === undefined ? 'Loading...'
			: sets === null ? 'The data could not be read. See the Rainmeter log.'
			: 'No saved values found.' );
	}


	function downloadRow( item ) {
		var element = node( 'div', 'row has-actions' ),
			authors = items( item.authors ).join( ', ' ),
			number  = encodeURIComponent( item.id ),
			report  = REPOSITORY + 'issues/new?template=report.yml&item_number=' + number
				+ '&title=%5BReport%5D%3A+item+' + number;

		if ( item.id === selected ) element.className += ' selected';

		element.appendChild( badge( item.name ));
		element.appendChild( node( 'span', 'title', item.name ));
		element.appendChild( node( 'span', 'sub', authors + ( item.type ? ' \u00B7 ' + item.type : '' )));

		// `download` is the copy the catalog scanned, and some items have none.
		if ( isWeb( item.download )) {
			element.appendChild( link( item.download, '\uE896', 'Download', 'action get' ));
		}
		else if ( isWeb( item.link )) {
			element.appendChild( link( item.link, '\uE896', 'Open the page of the author', 'action get' ));
		}

		element.appendChild( link( report, '\uE7C1', 'Report', 'action report' ));
		element.onclick = function() { select( item.id ); };

		return element;
	}


	function renderDownloads( downloads ) {
		var found = [];

		for ( var i = 0; i < downloads.length; i++ ) {
			var item = downloads[ i ];

			if ( matches([ item.name, items( item.authors ).join( ' ' ), item.type ])) found.push( item );
		}

		if ( !found.length ) {
			message( downloads.length ? 'No downloads found.' : 'Nothing available to download.' );
			return;
		}

		list.appendChild( node( 'div', 'section', 'Available' ));

		for ( var j = 0; j < found.length; j++ ) list.appendChild( downloadRow( found[ j ] ));
	}


	function renderList() {
		var current = data[ view ];

		// The table takes the place of the list, and has its own scrollbar. Set before
		// the list gets its scrollbar, which reads the height left below the note.
		content.className = view === 'datasets' ? 'as-table' : view === 'download' ? 'has-note' : '';

		if ( view === 'datasets' ) {
			renderDatasets( current );
			return;
		}

		clear( list );

		if ( current === undefined )   message( 'Loading...' );
		else if ( current === null )   message( 'The data could not be read. See the Rainmeter log.' );
		else if ( view === 'skins' )   renderSkins( current );
		else                           renderDownloads( current );

		// The first data arrives after the page is zoomed, when the height is final.
		if ( current !== undefined || list._lsdata ) scrollable( list );
	}


	/**
	 * Adds a labelled value to the details. Empty values are left out.
	 * @param {string} label
	 * @param {string} [value] - Line breaks are kept.
	 * @param {string} [className]
	 */
	function field( label, value, className ) {
		if ( !value ) return;

		var element = node( 'div', className ? 'field ' + className : 'field' );

		element.appendChild( node( 'div', 'label', label ));
		element.appendChild( node( 'div', 'value', value ));
		detail.appendChild( element );
	}


	/**
	 * Adds the name of the selected item at the top of the details.
	 * @param {string} title
	 * @param {string} subtitle
	 * @param {Array} [previews] - The first one goes behind the name. Only `https`
	 *                             addresses are loaded.
	 */
	function heading( title, subtitle, previews ) {
		var head = node( 'div', 'head' ),
			url  = String( previews && previews[ 0 ] || '' );

		if ( url.indexOf( 'https://' ) === 0 ) {
			head.className += ' banner';
			head.style.backgroundImage = 'url("' + url.replace( /["\\\r\n]/g, encodeURIComponent ) + '")';
			head.appendChild( node( 'div', 'shade' ));
		}

		head.appendChild( badge( title ));
		head.appendChild( node( 'div', 'head-title', title ));
		head.appendChild( node( 'div', 'head-sub', subtitle ));
		detail.appendChild( head );
	}


	/**
	 * Details of a download. What the scan of the catalog found is highlighted.
	 * @param {Object} item
	 */
	function downloadInfo( item ) {
		var scan = item.scan || {};

		heading( item.name, items( item.authors ).join( ', ' ), items( item.preview ));

		field( 'Description',  item.description );
		field( 'Type',         item.type );
		field( 'License',      item.license );
		field( 'Rainmeter',    item.rainmeterVersion );
		field( 'Dependencies', items( item.dependencies ).join( ', ' ));
		field( 'Updated',      String( item.updatedAt || '' ).slice( 0, 10 ));
		field( 'Link',         item.link );
		field( 'Scan',         scan.result );
		field( 'Commands that run programs', items( scan.commands ).join( '\n' ), 'warning' );
	}


	function renderInfo() {
		var item = view === 'datasets' ? null : find( selected );

		main.className = item ? 'has-detail' : '';
		unscrollable( detail );
		clear( detail );

		if ( !item ) {
			selected = null;
			return;
		}

		if ( view === 'download' ) downloadInfo( item );
		else                       skinInfo( item );

		scrollable( detail );
	}


	/**
	 * Details of an installed skin.
	 * @param {Object} skin
	 */
	function skinInfo( skin ) {
		var parts = skin.config.split( '\\' ),
			last  = parts.pop();

		// The whole config is a field below: here a long one would hide the skin.
		heading( last, skin.name || parts.join( '\\' ));

		field( 'Status',      skin.active > 0 ? 'Loaded: ' + skin.files[ skin.active - 1 ] : 'Not loaded' );
		field( 'Config',      skin.config );
		field( 'Files',       skin.files.join( ', ' ));
		field( 'Author',      skin.author );
		field( 'Version',     skin.version );
		field( 'License',     skin.license );
		field( 'Description', skin.information );
	}


	/**
	 * Sends a request to `script.lua`.
	 * @param {string} name
	 * @param {string} [value]
	 */
	function ask( name, value ) {
		try {
			if ( value === undefined ) window.external.call( name );
			else                       window.external.call( name, value );
		} catch ( error ) {}
	}


	/** Asks Lua for the data of the current view, when it was not received yet. */
	function request() {
		if ( !data[ view ] ) ask( VIEWS[ view ].request );
	}


	/**
	 * Switches the view.
	 * @param {string} name - Key of `VIEWS`.
	 */
	function open( name ) {
		document.getElementById( VIEWS[ view ].item ).className =
			document.getElementById( VIEWS[ view ].item ).className.replace( ' active', '' );

		view     = name;
		selected = null;
		query    = '';

		search.value = '';
		search.placeholder = VIEWS[ view ].hint;
		document.getElementById( VIEWS[ view ].item ).className += ' active';

		renderInfo();
		unscrollable( list );
		table.top();
		renderList();
		request();
	}


	/**
	 * Stores the data of a view and shows it when the view is open.
	 * @param {string} name - Key of `VIEWS`.
	 * @param {Array|null} value - `null` when it was not read.
	 */
	function receive( name, value ) {
		data[ name ] = value;

		// The skins are the first view: with them the page is ready to be seen.
		if ( name === 'skins' ) document.getElementById( 'loading' ).style.display = 'none';

		if ( name !== view ) return;

		renderInfo();
		renderList();
	}


	function filter() {
		var value = search.value.toLowerCase();

		if ( value === query ) return;

		query = value;
		renderList();
	}


	search.oninput = filter;
	search.onkeyup = filter;

	document.getElementById( 'close' ).onclick = function() {
		select( selected );
	};

	document.getElementById( VIEWS.skins.item ).onclick    = function() { open( 'skins' ); };
	document.getElementById( VIEWS.datasets.item ).onclick = function() { open( 'datasets' ); };
	document.getElementById( VIEWS.download.item ).onclick = function() { open( 'download' ); };


	window.bundle = {
		/** @param {Array|null} skins - Result of `skins.scan()`. */
		render: function( skins ) { receive( 'skins', skins ); },

		/** @param {Array|null} sets - Result of `datasets.list()`. */
		datasets: function( sets ) { receive( 'datasets', sets ); },

		/** @param {Array|null} downloads - Items of the community catalog. */
		download: function( downloads ) { receive( 'download', downloads ); }
	};

	renderList();
})();
