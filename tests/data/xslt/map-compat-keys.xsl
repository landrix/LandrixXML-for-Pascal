<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <!-- XPath 1.0 compatibility mode: a map constructor key and a map or
       array called directly take the first item -->
  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="map{(1, 2): 0} instance of map(*)"/></a>
      <b><xsl:value-of select="map{(1, 2): 0}?1"/></b>
      <c><xsl:value-of select="count(map{(1, 2): 0}?2)"/></c>
      <d><xsl:value-of select="map{('a', abs#1): 0}?a"/></d>
      <e><xsl:value-of select="map{(3 to 1, 2): 0}?2"/></e>
      <f><xsl:value-of select="map{1 to 3: 0} instance of map(*)"/></f>
      <g><xsl:value-of select="[7]((1, 2))"/></g>
      <h><xsl:value-of select="map{1: 7}((1, 2))"/></h>
      <i><xsl:value-of select="let $g := function($f as function(item()*) as item()*) {$f}(map{1: 7}) return $g(1)"/></i>
    </out>
  </xsl:template>
</xsl:stylesheet>
