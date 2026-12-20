<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" use-when="$count = 2">
<!-- included by static-variables.xsl: its static variables are in scope there (and here) -->
<xsl:variable name="included" static="yes" select="if ($twice = 4) then 'yes' else 'no'"/>
</xsl:stylesheet>
