<?php
/**
 * Fcgi-request.php <unix socket> <script path> : one FastCGI GET to a php-fpm pool, prints the response body.
 * Used by tests/fpm-pool.test.sh against a scratch php-fpm; never pointed at the live sockets.
 *
 * @package DevStack
 */

$devstack_sock = stream_socket_client( 'unix://' . $argv[1], $devstack_errno, $devstack_errstr, 5 );
if ( false === $devstack_sock ) {
	fwrite( STDERR, "connect {$argv[1]}: $devstack_errstr\n" );
	exit( 1 );
}

/**
 * One FastCGI record: version 1, request id 1, no padding.
 *
 * @param int    $type    Record type.
 * @param string $content Record body.
 */
function devstack_fcgi_record( $type, $content ) {
	return pack( 'CCnnCx', 1, $type, 1, strlen( $content ), 0 ) . $content;
}

/**
 * One name-value pair, lengths encoded as FastCGI wants (1 byte below 128, else 4 bytes with the high bit set).
 *
 * @param string $name  Parameter name.
 * @param string $value Parameter value.
 */
function devstack_fcgi_pair( $name, $value ) {
	$len = function ( $s ) {
		return 128 > strlen( $s ) ? chr( strlen( $s ) ) : pack( 'N', strlen( $s ) | 0x80000000 );
	};
	return $len( $name ) . $len( $value ) . $name . $value;
}

$devstack_params = array(
	'GATEWAY_INTERFACE' => 'CGI/1.1',
	'REQUEST_METHOD'    => 'GET',
	'SCRIPT_FILENAME'   => $argv[2],
	'SCRIPT_NAME'       => '/' . basename( $argv[2] ),
	'QUERY_STRING'      => '',
	'SERVER_PROTOCOL'   => 'HTTP/1.1',
	'REMOTE_ADDR'       => '127.0.0.1',
);
$devstack_body   = '';
foreach ( $devstack_params as $devstack_k => $devstack_v ) {
	$devstack_body .= devstack_fcgi_pair( $devstack_k, $devstack_v );
}
// BEGIN_REQUEST (role responder, close after), PARAMS, empty PARAMS, empty STDIN.
fwrite( $devstack_sock, devstack_fcgi_record( 1, pack( 'nCx5', 1, 0 ) ) . devstack_fcgi_record( 4, $devstack_body ) . devstack_fcgi_record( 4, '' ) . devstack_fcgi_record( 5, '' ) );

$devstack_out = '';
while ( ! feof( $devstack_sock ) ) {
	$devstack_h = stream_get_contents( $devstack_sock, 8 );
	if ( 8 > strlen( $devstack_h ) ) {
		break;
	}
	$devstack_r = unpack( 'Cversion/Ctype/nid/nlen/Cpad/Cres', $devstack_h );
	$devstack_c = 0 < $devstack_r['len'] ? stream_get_contents( $devstack_sock, $devstack_r['len'] ) : '';
	if ( 0 < $devstack_r['pad'] ) {
		stream_get_contents( $devstack_sock, $devstack_r['pad'] );
	}
	if ( 6 === $devstack_r['type'] ) { // STDOUT.
		$devstack_out .= $devstack_c;
	} elseif ( 3 === $devstack_r['type'] ) { // END_REQUEST.
		break;
	}
}
$devstack_split = strpos( $devstack_out, "\r\n\r\n" );
echo false === $devstack_split ? $devstack_out : substr( $devstack_out, $devstack_split + 4 );
