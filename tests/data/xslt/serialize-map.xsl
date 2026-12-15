<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- fn:serialize with an options map in an XSLT 3.0 stylesheet: the json
     method on maps, arrays and nodes, indentation, a character map, and
     the xml method with parameters from the map -->
<xsl:variable name="tree">
  <list><item n="1">a &amp; b</item><item n="2"/></list>
</xsl:variable>
<xsl:variable name="data" select="map{'name': 'x/y', 'values': [1, 2.5, 1e3, true(), ()], 'empty': map{}}"/>
<xsl:template match="/">
  <out>
    <json><xsl:value-of select="serialize(array{1 to 3}, map{'method': 'json'})"/></json>
    <keys><xsl:value-of select="serialize(map{'a': [map{'b': 'c'}]}, map{'method': 'json'})"/></keys>
    <indented><xsl:value-of select="serialize($data?values, map{'method': 'json', 'indent': true()})"/></indented>
    <long><xsl:value-of select="serialize(array{(1 to 30) ! string(.)}, map{'method': 'json', 'indent': true()})"/></long>
    <node><xsl:value-of select="serialize([$tree/list/item[1], codepoints-to-string((233, 9))], map{'method': 'json'})"/></node>
    <ascii><xsl:value-of select="serialize(codepoints-to-string((233, 8364)), map{'method': 'json', 'encoding': 'US-ASCII'})"/></ascii>
    <mapped><xsl:value-of select="serialize(['a&amp;b', $tree/list], map{'method': 'json', 'use-character-maps': map{'&amp;': '+'}})"/></mapped>
    <text><xsl:value-of select="serialize(data($tree//item/@n), map{'method': 'text', 'item-separator': '|'})"/></text>
    <xml><xsl:value-of select="serialize($tree, map{'omit-xml-declaration': false(), 'indent': true()})"/></xml>
    <round-trip><xsl:value-of select="deep-equal(parse-json(serialize($data, map{'method': 'json'})), $data)"/></round-trip>
  </out>
</xsl:template>
</xsl:stylesheet>
