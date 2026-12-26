<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- HTML 4 with a character map and disable-output-escaping -->
<xsl:output method="html" version="4.0" encoding="us-ascii" use-character-maps="m"/>
<xsl:character-map name="m"><xsl:output-character character="&#160;" string="&amp;#160;"/><xsl:output-character character="&#252;" string="&amp;uuml;"/><xsl:output-character character="&#150;" string="-"/></xsl:character-map>
<xsl:template match="/">
<html><body title="&#252;&#8364;"><p>&#160;&#150;&#228;&#252;</p><p><xsl:text disable-output-escaping="yes">&amp;nbsp;&lt;br&gt;</xsl:text>x</p></body></html>
</xsl:template>
</xsl:stylesheet>
