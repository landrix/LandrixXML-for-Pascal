<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:math="http://www.w3.org/2005/xpath-functions/math" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: the functions the target expression can call (XSLT
     3.0 10.4.1). Each name is called with the arguments after it; the
     result is ok, or the error code of the call. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:key name="k" match="e" use="string(.)"/>
<xsl:decimal-format name="de" decimal-separator="," grouping-separator="."/>
<xsl:accumulator name="a" initial-value="0"><xsl:accumulator-rule match="e" select="$value + 1"/></xsl:accumulator>
<xsl:mode use-accumulators="a"/>
<xsl:function name="f:private" visibility="private"><xsl:param name="x"/><xsl:sequence select="$x * 2"/></xsl:function>
<xsl:function name="f:public" visibility="public"><xsl:param name="x"/><xsl:sequence select="$x * 3"/></xsl:function>
<xsl:function name="f:default"><xsl:param name="x"/><xsl:sequence select="$x * 4"/></xsl:function>
<xsl:function name="f:final" visibility="final"><xsl:param name="x"/><xsl:sequence select="$x * 5"/></xsl:function>
<xsl:function name="f:recursive" visibility="public"><xsl:param name="x"/><xsl:sequence select="if ($x le 1) then 1 else $x * f:recursive($x - 1)"/></xsl:function>
<xsl:function name="f:group" visibility="public"><xsl:sequence select="current-group()"/></xsl:function>
<xsl:variable name="calls" as="xs:string*" select="
  'current()', 'current-group()', 'current-grouping-key()', 'current-merge-group()', 'current-merge-key()',
  'current-output-uri()', 'regex-group(0)', 'key(''k'', ''x'')', 'document('''')', 'system-property(''xsl:version'')',
  'available-system-properties()', 'function-available(''current'')', 'element-available(''xsl:if'')',
  'type-available(''xs:integer'')', 'unparsed-entity-uri(''x'')', 'unparsed-entity-public-id(''x'')',
  'accumulator-before(''a'')', 'accumulator-after(''a'')', 'stream-available(''x'')',
  'generate-id()', 'generate-id(.)', 'format-number(1.5, ''0.00'')', 'format-number(1234.5, ''0.000,0'', ''de'')',
  'format-date(xs:date(''2020-01-02''), ''[Y]'')', 'format-time(xs:time(''10:11:12''), ''[H]'')',
  'format-dateTime(xs:dateTime(''2020-01-02T10:11:12''), ''[Y]'')', 'format-integer(5, ''w'')',
  'copy-of()', 'copy-of(.)', 'snapshot()', 'snapshot(.)',
  'doc(''evaluate-functions.xml'')', 'doc-available(''evaluate-functions.xml'')',
  'unparsed-text(''evaluate-functions.xml'')', 'unparsed-text-lines(''evaluate-functions.xml'')',
  'unparsed-text-available(''evaluate-functions.xml'')', 'json-to-xml(''[1]'')', 'xml-to-json(json-to-xml(''[1]''))',
  'parse-json(''[1]'')', 'parse-xml(''&lt;a/&gt;'')', 'serialize(.)', 'analyze-string(''a'', ''a'')',
  'static-base-uri()', 'resolve-uri(''x'')', 'default-collation()',
  'random-number-generator()', 'math:pi()', 'map:size(map{})', 'array:size([])', 'id(''x'')', 'root()',
  'head((1, 2))', 'sort((2, 1))', 'for-each((1, 2), function($x) { $x })', 'xs:integer(''3'')',
  'f:private(2)', 'f:public(2)', 'f:default(2)', 'f:final(2)', 'f:recursive(5)',
  'f:public#1(2)', 'f:private#1(2)', 'current#0', 'key#2'"/>
<xsl:template match="/">
<out>
  <xsl:variable name="doc" select="."/>
  <xsl:for-each select="$calls">
    <t call="{.}"><xsl:try><xsl:variable name="v" as="item()*"><xsl:evaluate xpath="." context-item="$doc"/></xsl:variable>{if (exists($v) or . = ('id(''x'')')) then 'ok' else 'empty'}<xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  </xsl:for-each>
  <!-- values -->
  <t n="decimal-format"><xsl:evaluate xpath="'format-number(1234.5, ''0.000,0'', ''de'')'"/></t>
  <t n="stylesheet-functions"><xsl:evaluate xpath="'f:public(2), f:final(2), f:recursive(5), f:public#1(4)'"/></t>
  <t n="snapshot"><xsl:evaluate xpath="'name(snapshot(.)/..), snapshot(.) is .'" context-item="/doc/e[1]"/></t>
  <!-- a stylesheet function the expression calls has no current group -->
  <t n="no-group"><xsl:for-each-group select="1, 2, 3" group-by=". mod 2"><xsl:try><xsl:evaluate xpath="'f:group()'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></xsl:for-each-group></t>
</out>
</xsl:template>
</xsl:stylesheet>
