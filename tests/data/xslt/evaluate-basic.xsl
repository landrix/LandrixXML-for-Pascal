<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate (XSLT 3.0 10.4): the target expression, its focus, its
     variables, the as type and the error codes. f:any hides the static
     type of a value (Saxon would report some of the errors when it
     compiles the stylesheet). -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:variable name="g" select="5"/>
<xsl:function name="f:any" as="item()*"><xsl:param name="x" as="item()*"/><xsl:sequence select="$x"/></xsl:function>
<xsl:function name="f:twice" visibility="public"><xsl:param name="x"/><xsl:sequence select="$x * 2"/></xsl:function>
<xsl:function name="f:ev" visibility="public"><xsl:param name="x"/><xsl:evaluate xpath="$x"/></xsl:function>
<xsl:template match="/">
<xsl:variable name="loc" select="6"/>
<out>
  <!-- the expression and its focus -->
  <t n="literal"><xsl:evaluate xpath="'1 + 2'"/></t>
  <t n="node"><xsl:evaluate xpath="/doc/expr" context-item="/"><xsl:with-param name="n" select="10"/></xsl:evaluate></t>
  <t n="untyped"><xsl:evaluate xpath="xs:untypedAtomic('2 * 3')"/></t>
  <t n="uri"><xsl:evaluate xpath="xs:anyURI('7')"/></t>
  <t n="white-space"><xsl:evaluate xpath="'  4  '"/></t>
  <t n="context-node"><xsl:evaluate xpath="'name(..), count(//e), position(), last()'" context-item="/doc/e[1]"/></t>
  <t n="context-atomic"><xsl:evaluate xpath="'. * 2, position(), last()'" context-item="21"/></t>
  <t n="context-map"><xsl:evaluate xpath="'?a'" context-item="map{'a': 5}"/></t>
  <t n="context-function"><xsl:evaluate xpath="'.(3)'" context-item="function($x) { $x * 2 }"/></t>
  <t n="context-none"><xsl:try><xsl:evaluate xpath="'.'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="context-none-position"><xsl:try><xsl:evaluate xpath="'position()'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="context-empty"><xsl:try><xsl:evaluate xpath="'.'" context-item="f:any(())"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="context-two"><xsl:try><xsl:evaluate xpath="'.'" context-item="f:any((1, 2))"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="no-focus-needed"><xsl:evaluate xpath="'(4, 5, 6)[last()]'"/></t>
  <!-- the variables -->
  <t n="child-params"><xsl:evaluate xpath="'$a + $b'"><xsl:with-param name="a" select="1"/><xsl:with-param name="b">2</xsl:with-param></xsl:evaluate></t>
  <t n="child-param-as"><xsl:evaluate xpath="'$a instance of xs:double'"><xsl:with-param name="a" select="1" as="xs:double"/></xsl:evaluate></t>
  <t n="child-param-as-error"><xsl:try><xsl:evaluate xpath="'$a'"><xsl:with-param name="a" select="f:any('x')" as="xs:integer"/></xsl:evaluate><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="child-param-focus"><xsl:for-each select="/doc/e[2]"><xsl:evaluate xpath="'$a'" context-item="/doc/e[1]"><xsl:with-param name="a" select="string(@id)"/></xsl:evaluate></xsl:for-each></t>
  <t n="child-param-tree"><xsl:evaluate xpath="'$a instance of document-node(), string($a)'"><xsl:with-param name="a">t</xsl:with-param></xsl:evaluate></t>
  <t n="child-param-empty"><xsl:evaluate xpath="'$a instance of xs:string, string-length($a)'"><xsl:with-param name="a"/></xsl:evaluate></t>
  <t n="child-param-prefix"><xsl:evaluate xpath="'$f:a, $Q{urn:f}a'"><xsl:with-param name="f:a" select="1"/></xsl:evaluate></t>
  <t n="map"><xsl:evaluate xpath="'$a + 1'" with-params="map{xs:QName('a'): 1}"/></t>
  <t n="map-prefix"><xsl:evaluate xpath="'$f:a, $Q{urn:f}a'" with-params="map{QName('urn:f', 'x:a'): 1}"/></t>
  <t n="map-and-child"><xsl:evaluate xpath="'$a + $b'" with-params="map{xs:QName('b'): 10}"><xsl:with-param name="a" select="2"/></xsl:evaluate></t>
  <t n="map-over-child"><xsl:evaluate xpath="'$a'" with-params="map{xs:QName('a'): 1}"><xsl:with-param name="a" select="2"/></xsl:evaluate></t>
  <t n="map-empty"><xsl:evaluate xpath="'1'" with-params="map{}"/></t>
  <t n="map-string-key"><xsl:try><xsl:evaluate xpath="'1'" with-params="f:any(map{'a': 1})"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="map-mixed-keys"><xsl:try><xsl:evaluate xpath="'$a'" with-params="f:any(map{xs:QName('a'): 1, 2: 3})"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="variable-shadowed"><xsl:evaluate xpath="'for $a in 5 return $a'"><xsl:with-param name="a" select="3"/></xsl:evaluate></t>
  <t n="local-variables"><xsl:evaluate xpath="'let $x := 1 return for $y in (1, 2) return $x + $y + $a'" with-params="map{xs:QName('a'): 1}"/></t>
  <t n="global-variable"><xsl:try><xsl:evaluate xpath="'$g'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="local-variable"><xsl:try><xsl:evaluate xpath="'$loc'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <!-- the result -->
  <t n="sequence"><xsl:evaluate xpath="'1, ''a'', 2.5'"/></t>
  <t n="nodes-copied"><xsl:evaluate xpath="'/doc/e[2]/@id, /doc/e[1]'" context-item="/"/></t>
  <t n="node-identity"><xsl:variable name="v" as="item()*"><xsl:evaluate xpath="'/doc/e[1]'" context-item="/"/></xsl:variable>{$v is /doc/e[1]}</t>
  <t n="map-result"><xsl:variable name="v" as="map(*)"><xsl:evaluate xpath="'map{1: 2}'"/></xsl:variable>{$v(1)}</t>
  <t n="inline-function"><xsl:variable name="v" as="function(*)"><xsl:evaluate xpath="'function($x) { $x + $a }'" with-params="map{xs:QName('a'): 1}"/></xsl:variable>{$v(10)}</t>
  <t n="as-atomized"><xsl:evaluate xpath="'/doc/e[2]'" as="xs:integer" context-item="/"/></t>
  <t n="as-promoted"><xsl:variable name="v" as="item()"><xsl:evaluate xpath="'1'" as="xs:double"/></xsl:variable>{$v instance of xs:double}</t>
  <t n="as-empty"><xsl:evaluate xpath="'()'" as="xs:integer?"/></t>
  <t n="as-node"><xsl:variable name="v" as="element()*"><xsl:evaluate xpath="'/doc/e'" as="element()*" context-item="/"/></xsl:variable>{count($v)}</t>
  <t n="as-two"><xsl:try><xsl:evaluate xpath="'1, 2'" as="xs:integer"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="as-none"><xsl:try><xsl:evaluate xpath="'()'" as="xs:integer"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="as-other-type"><xsl:try><xsl:evaluate xpath="'''a'''" as="xs:integer"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <!-- functions of the stylesheet -->
  <t n="function"><xsl:evaluate xpath="'f:twice(21)'"/></t>
  <t n="nested"><xsl:evaluate xpath="'f:ev(''1 + 1'')'"/></t>
  <t n="in-for-each-group"><xsl:for-each-group select="1, 2, 3" group-by=". mod 2"><xsl:evaluate xpath="'f:twice($k)'"><xsl:with-param name="k" select="current-grouping-key()"/></xsl:evaluate></xsl:for-each-group></t>
  <t n="loop"><xsl:for-each select="1 to 3"><xsl:evaluate xpath="'$i * $i'"><xsl:with-param name="i" select="."/></xsl:evaluate></xsl:for-each></t>
  <t n="loop-strings"><xsl:for-each select="'1', '$i', '$i + 1', '1'"><xsl:evaluate xpath="."><xsl:with-param name="i" select="position()"/></xsl:evaluate></xsl:for-each></t>
  <!-- errors -->
  <t n="xpath-number"><xsl:try><xsl:evaluate xpath="f:any(42)"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="xpath-empty-sequence"><xsl:try><xsl:evaluate xpath="f:any(())"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="xpath-two"><xsl:try><xsl:evaluate xpath="f:any(('1', '2'))"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="syntax"><xsl:try><xsl:evaluate xpath="'1 +'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="empty"><xsl:try><xsl:evaluate xpath="''"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="comment-only"><xsl:try><xsl:evaluate xpath="'(: c :)'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="braces"><xsl:try><xsl:evaluate xpath="'{1}'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="unknown-function"><xsl:try><xsl:evaluate xpath="'nosuch(1)'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="wrong-arity"><xsl:try><xsl:evaluate xpath="'count(1, 2)'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="unknown-prefix"><xsl:try><xsl:evaluate xpath="'zz:x(1)'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="unknown-type"><xsl:try><xsl:evaluate xpath="'1 instance of xs:nosuch'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="unknown-axis"><xsl:try><xsl:evaluate xpath="'nosuch::x'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="division"><xsl:try><xsl:evaluate xpath="'1 div 0'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="error-function"><xsl:try><xsl:evaluate xpath="'error(QName(''urn:f'', ''boom''))'"/><xsl:catch>!{namespace-uri-from-QName($err:code)} {local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="type-error"><xsl:try><xsl:evaluate xpath="'1 + ''a'''"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="argument-type"><xsl:try><xsl:evaluate xpath="'string-length(1)'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="function-error"><xsl:try><xsl:evaluate xpath="'f:twice(''a'')'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="no-compatibility"><xsl:try><xsl:evaluate xpath="'1 + (1, 2)'" version="1.0"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="fallback-not-used"><xsl:evaluate xpath="'$a'"><xsl:fallback>fallback</xsl:fallback><xsl:with-param name="a" select="3"/></xsl:evaluate></t>
</out>
</xsl:template>
</xsl:stylesheet>
