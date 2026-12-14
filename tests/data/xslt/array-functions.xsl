<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  xmlns:f="urn:f" exclude-result-prefixes="xs array f">
  <xsl:variable name="items" as="array(element(i))" select="array{//i}"/>
  <xsl:function name="f:show" as="xs:string">
    <xsl:param name="a" as="array(*)"/>
    <xsl:sequence select="string-join(array:for-each($a, function($m) { string-join($m ! string(.), '+') })?*, ',')"/>
  </xsl:function>
  <xsl:template match="/">
    <out>
      <size><xsl:value-of select="array:size($items)"/></size>
      <sorted><xsl:value-of select="f:show(array:for-each(array:sort($items, (), function($i) { $i/@k, xs:integer($i/@v) }), function($i) { $i/@v }))"/></sorted>
      <filter><xsl:value-of select="array:size(array:filter($items, function($i) { $i/@k = 'a' }))"/></filter>
      <fold><xsl:value-of select="array:fold-left($items, 0, function($s, $i) { $s + $i/@v })"/></fold>
      <right><xsl:value-of select="array:fold-right($items, '', function($i, $s) { $i/@k || $s })"/></right>
      <pair><xsl:value-of select="f:show(array:for-each-pair($items, array:reverse($items), function($x, $y) { $x/@v * $y/@v }))"/></pair>
      <parts><xsl:value-of select="f:show(array:join((array:subarray(array{1 to 100}, 40, 3), array:remove([1, 2, 3], 2), array:insert-before([5], 1, (3, 4)))))"/></parts>
      <change><xsl:value-of select="f:show(array:put(array:append(array:tail(array{1 to 40}), 41), 39, 'x'))"/></change>
      <head><xsl:value-of select="array:head($items)/@k, array:get($items, 4)/@v"/></head>
      <available><xsl:value-of select="function-available('array:size', 1), function-available('array:subarray', 3),
        function-available('array:subarray', 4), function-available('array:nope')"/></available>
      <flat><xsl:value-of select="array:flatten([1, [2, [3]], $items])"/></flat>
      <xsl:apply-templates select="array:flatten(array:filter($items, function($i) { $i/@v > 2 }))"/>
    </out>
  </xsl:template>
  <xsl:template match="i">
    <i v="{@v}"/>
  </xsl:template>
</xsl:stylesheet>
