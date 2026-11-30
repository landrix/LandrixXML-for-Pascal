<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:output="http://www.w3.org/2010/xslt-xquery-serialization" xmlns:p="urn:p">
<!-- fn:serialize in a stylesheet: source nodes, a temporary tree with
     namespaces, atomic values, and parameters built by the stylesheet
     (indentation, item separator, a character map, cdata sections) -->
<xsl:variable name="tree">
  <p:list xmlns:x="urn:x"><item n="1">a &amp; b</item><item n="2"/><x:note>&lt;t&gt;</x:note></p:list>
</xsl:variable>
<xsl:variable name="indent" as="element()">
  <output:serialization-parameters><output:indent value="yes"/></output:serialization-parameters>
</xsl:variable>
<xsl:variable name="sep" as="element()">
  <output:serialization-parameters><output:item-separator value="; "/></output:serialization-parameters>
</xsl:variable>
<xsl:variable name="map" as="element()">
  <output:serialization-parameters>
    <output:use-character-maps><output:character-map character="&amp;" map-string="+"/></output:use-character-maps>
    <output:cdata-section-elements value="Q{{urn:x}}note"/>
    <output:omit-xml-declaration value="no"/>
  </output:serialization-parameters>
</xsl:variable>
<xsl:template match="/">
  <out>
    <source><xsl:value-of select="serialize(doc/order)"/></source>
    <tree><xsl:value-of select="serialize($tree)"/></tree>
    <item><xsl:value-of select="serialize($tree/p:list/item[1])"/></item>
    <indented><xsl:value-of select="serialize($tree, $indent)"/></indented>
    <atomic><xsl:value-of select="serialize((1, 'two', 3.5, data(doc/order/@id)))"/></atomic>
    <separated><xsl:value-of select="serialize(($tree//item, 7), $sep)"/></separated>
    <mapped><xsl:value-of select="serialize($tree, $map)"/></mapped>
    <round-trip><xsl:copy-of select="parse-xml(serialize(doc/order))"/></round-trip>
  </out>
</xsl:template>
</xsl:stylesheet>
