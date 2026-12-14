<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
  <xsl:param name="p" as="array(xs:integer)" select="[1, 2]"/>
  <xsl:variable name="m" as="map(xs:string, xs:integer)" select="map{'a': 1, 'b': 2}"/>
  <xsl:variable name="g" as="function(xs:string) as xs:integer" select="map{'a': 7}"/>
  <xsl:variable name="h" as="function(xs:string) as xs:integer?" select="map{'a': 7}"/>
  <xsl:function name="f:size" as="map(xs:string, item()*)">
    <xsl:param name="a" as="array(*)"/>
    <xsl:sequence select="map{'n': count($a?*)}"/>
  </xsl:function>
  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="$p instance of array(xs:integer), $p(2)"/></a>
      <b><xsl:value-of select="$m instance of map(xs:string, xs:integer), $m?b"/></b>
      <c><xsl:value-of select="$g('a'), $g instance of map(*), $h instance of map(*)"/></c>
      <d><xsl:value-of select="f:size([1, (2, 3)])?n"/></d>
      <e><xsl:call-template name="t"><xsl:with-param name="q" select="[[1], [2, 3]]"/></xsl:call-template></e>
      <f><xsl:value-of select="$m instance of function(xs:anyAtomicType) as xs:integer?, $p instance of function(xs:integer) as xs:decimal"/></f>
    </out>
  </xsl:template>
  <xsl:template name="t">
    <xsl:param name="q" as="array(array(xs:integer))"/>
    <xsl:value-of select="$q?2?2"/>
  </xsl:template>
</xsl:stylesheet>
