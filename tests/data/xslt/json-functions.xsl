<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<!-- parse-json, json-doc (relative to the static base URI), json-to-xml (new nodes in every call, templates and keys on them), xml-to-json, serialize with a map, random-number-generator, map and array functions, a map in a pattern -->
<xsl:variable name="doc" select="json-doc('_json.json')"/>
<xsl:variable name="hit" select="map{'t': true()}"/>
<xsl:key name="k" match="*[@key]" use="@key"/>
<xsl:template match="*:string"><s><xsl:value-of select="."/></s></xsl:template>
<xsl:template match="x[$hit(string(.))]">hit</xsl:template>
<xsl:template match="/">
<out><a><xsl:variable name="j" select="parse-json('{&quot;a&quot;: [1, true, null], &quot;b&quot;: {&quot;c&quot;: &quot;d&quot;}}')"/><xsl:value-of select="$j?a?1, $j?a?2, empty($j?a?3), $j?b?c, $j?a?1 instance of xs:double"/></a>
<b xml:base="sub/"><xsl:value-of select="json-doc('../_json.json')?b?c, $doc?a?2"/></b>
<c><xsl:variable name="x" select="json-to-xml('{&quot;a&quot;: [1, &quot;s&quot;], &quot;b&quot;: 2}')"/><xsl:copy-of select="$x"/><xsl:value-of select="$x is $x, $x//*:number, count($x//*[@key])"/><xsl:apply-templates select="$x//*:string"/><xsl:value-of select="key('k', 'b', $x)"/></c>
<d><xsl:value-of select="json-to-xml('[1]') is json-to-xml('[1]'), count(json-to-xml('[1]') | json-to-xml('[1]'))"/></d>
<e><xsl:variable name="m"><map xmlns="http://www.w3.org/2005/xpath-functions"><number key="a">1</number><array key="b"><string>x</string></array></map></xsl:variable><xsl:value-of select="xml-to-json($m), xml-to-json(json-to-xml('{&quot;q&quot;:[true]}'))"/></e>
<f><xsl:value-of select="serialize(map{'a': [1, 2]}, map{'method': 'json'}), serialize([1, map{}], map{'method': 'adaptive'}), serialize(/doc, map{'omit-xml-declaration': true()})"/></f>
<g><xsl:value-of select="let $r := random-number-generator(1) return ($r?number = random-number-generator(1)?number, sort($r?permute(1 to 5)), $r?next()?number instance of xs:double)"/></g>
<h><xsl:value-of select="function-lookup(xs:QName('map:size'), 1)(map{1: 2}), array:flatten(array:reverse(array:append([1, 2], 3))), map:for-each(map{'a': 1}, function($k, $v) { $k || $v })"/></h>
<i><xsl:apply-templates select="/doc/x"/></i>
<j><xsl:for-each-group select="map:for-each(map{'a': 1, 'b': 1, 'c': 2}, function($k, $v) { map{'k': $k, 'v': $v} })" group-by="?v"><g n="{current-grouping-key()}"><xsl:value-of select="sort(current-group()?k)"/></g></xsl:for-each-group></j>
</out>
</xsl:template>
</xsl:stylesheet>
