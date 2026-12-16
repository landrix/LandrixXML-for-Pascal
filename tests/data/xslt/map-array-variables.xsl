<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<!-- maps and arrays in global, local, tunnel and iterate variables and parameters, as types of variables, parameters, templates and functions, coerced to function types -->
<xsl:variable name="g" select="map{'a': 1, 'b': ['x']}"/>
<xsl:variable name="h" select="$g?a + 1"/>
<xsl:template match="doc"><xsl:call-template name="tunnel"/></xsl:template>
<xsl:template name="tunnel"><xsl:param name="m" as="map(xs:string, array(xs:integer))" tunnel="yes"/><xsl:value-of select="$m?a?2"/></xsl:template>
<xsl:template name="t"><xsl:param name="q" as="array(*)" select="[3, 4]"/><xsl:value-of select="array:size($q), $q?1"/></xsl:template>
<xsl:template name="r" as="map(xs:string, xs:integer)"><xsl:sequence select="map{'n': 9}"/></xsl:template>
<xsl:function name="f:squares"><xsl:param name="n"/><xsl:variable name="m" select="map:merge(for $i in 1 to $n return map{$i: $i * $i})"/><xsl:sequence select="sum(map:keys($m) ! $m(.))"/></xsl:function>
<xsl:function name="f:pair" as="array(xs:string)"><xsl:sequence select="['a', 'b']"/></xsl:function>
<xsl:function name="f:index" as="map(xs:string, xs:decimal)"><xsl:sequence select="map{'b': 3}"/></xsl:function>
<xsl:function name="f:apply"><xsl:param name="m" as="function(*)"/><xsl:sequence select="if ($m instance of map(*)) then $m('a') else $m(2)"/></xsl:function>
<xsl:template match="/">
<out><a><xsl:value-of select="$g?b?1, map:size($g), $h"/></a>
<b><xsl:variable name="v" as="map(xs:string, array(xs:integer))"><xsl:sequence select="map{'k': [1, 2]}"/></xsl:variable><xsl:value-of select="$v?k?2"/></b>
<c><xsl:apply-templates select="doc"><xsl:with-param name="m" select="map{'a': [1, 2]}" tunnel="yes"/></xsl:apply-templates></c>
<d><xsl:call-template name="t"/>|<xsl:call-template name="t"><xsl:with-param name="q" select="[7]"/></xsl:call-template></d>
<e><xsl:iterate select="1 to 3"><xsl:param name="acc" as="map(*)" select="map{}"/><xsl:on-completion><xsl:value-of select="for $k in sort(map:keys($acc)) return $acc($k)" separator=","/></xsl:on-completion><xsl:next-iteration><xsl:with-param name="acc" select="map:put($acc, ., . * 2)"/></xsl:next-iteration></xsl:iterate></e>
<f><xsl:value-of select="f:squares(3), f:pair()?2, f:index()?b"/></f>
<g><xsl:variable name="m" as="function(xs:string) as xs:double" select="map{'a': 1}"/><xsl:value-of select="$m('a') instance of xs:double, f:apply(map{'a': 5}), f:apply(['x', 6])"/></g>
<h><xsl:variable name="r" as="map(*)"><xsl:call-template name="r"/></xsl:variable><xsl:value-of select="$r?n"/></h>
<i><xsl:variable name="u" as="array(*)+" select="[1], [2]"/><xsl:variable name="z" as="map(*)?" select="()"/><xsl:value-of select="count($u), empty($z)"/></i>
<j><xsl:value-of select="[1] instance of function(*), [()] instance of array(xs:string), map{} instance of map(xs:string, xs:string)"/></j>
</out>
</xsl:template>
</xsl:stylesheet>
